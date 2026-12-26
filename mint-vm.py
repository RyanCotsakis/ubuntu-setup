"""Manage disposable Linux Mint guests on the local system libvirt connection."""

import argparse
import fcntl
import hashlib
import ipaddress
import json
import os
from pathlib import Path
import platform
import pwd
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import uuid
from xml.etree import ElementTree as ET


STATE = Path("/var/lib/ubuntu-setup-mint")
IMAGES = Path("/var/lib/libvirt/images")
DNSMASQ = Path("/var/lib/libvirt/dnsmasq")
LOCK = Path("/run/lock/ubuntu-setup-mint.lock")
FORWARDING = STATE / "forwarding"
BOOT_ID = Path("/proc/sys/kernel/random/boot_id")
IP_FORWARD = Path("/proc/sys/net/ipv4/ip_forward")
MINT_DOWNLOAD = "https://linuxmint.com/download.php"
MINT_MIRROR = "https://mirrors.kernel.org/linuxmint/stable"
MINT_KEY = "27DEB15644C6B3CF3BD7D291300F846BA25BAE09"
NONPUBLIC = (
    "0.0.0.0/8", "10.0.0.0/8", "100.64.0.0/10", "127.0.0.0/8",
    "169.254.0.0/16", "172.16.0.0/12", "192.0.0.0/24", "192.0.2.0/24",
    "192.88.99.0/24", "192.168.0.0/16", "198.18.0.0/15", "198.51.100.0/24",
    "203.0.113.0/24", "224.0.0.0/4", "240.0.0.0/4",
)


def run(*args, capture=False, input_text=None, check=True):
    return subprocess.run(
        args, check=check, text=True, input=input_text,
        stdout=subprocess.PIPE if capture else None,
        env={**os.environ, "LC_ALL": "C"},
    )


def output(*args):
    return run(*args, capture=True).stdout.strip()


def virsh(*args):
    return output("virsh", "-c", "qemu:///system", *args)


def uuids(kind, *flags):
    return set(virsh(kind, *flags, "--uuid").splitlines())


def save(path, values):
    temporary = path.with_suffix(".tmp")
    temporary.write_text(json.dumps(values) + "\n")
    temporary.replace(path)


def download(url, destination):
    # Keep the download files root-owned without giving curl access to host admin files.
    account = pwd.getpwnam("nobody")
    with destination.open("wb") as target:
        subprocess.run(
            ["curl", "--disable", "--fail", "--silent", "--show-error", "--location",
             "--proto", "=https", "--proto-redir", "=https", "--connect-timeout", "20",
             "--speed-limit", "1024", "--speed-time", "45", url],
            check=True, stdout=target, cwd="/", user=account.pw_uid, group=account.pw_gid,
            extra_groups=(),
        )


def latest_release(page):
    match = re.search(r"<title>\s*Download Linux Mint ([0-9]+(?:\.[0-9]+)*)\s*-", page)
    if not match:
        raise RuntimeError("Could not identify the stable release on Linux Mint's download page.")
    return match[1]


def sha256(path):
    with path.open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def download_iso(guest):
    directory = guest.directory
    with tempfile.TemporaryDirectory(prefix="download-", dir=directory) as work_dir:
        work = Path(work_dir)
        download(MINT_DOWNLOAD, work / "release.html")
        release = latest_release((work / "release.html").read_text())
        filename = f"linuxmint-{release}-xfce-64bit.iso"
        base = f"{MINT_MIRROR}/{release}"
        print(f"Checking signed checksums for Linux Mint {release} Xfce.", flush=True)
        for name in ("sha256sum.txt", "sha256sum.txt.gpg"):
            download(f"{base}/{name}", work / name)

        download(f"https://keys.openpgp.org/vks/v1/by-fingerprint/{MINT_KEY}", work / "mint.asc")
        key_home = work / "gnupg"
        key_home.mkdir(mode=0o700)
        gpg = ("gpg", "--no-options", "--homedir", str(key_home), "--batch", "--no-autostart")
        # A detached keyring limits verification to the documented Mint fingerprint.
        run(*gpg, "--import", str(work / "mint.asc"))
        run(*gpg, "--output", str(work / "mint.gpg"), "--export", MINT_KEY)
        run(
            "gpgv", "--homedir", str(key_home), "--keyring", str(work / "mint.gpg"),
            str(work / "sha256sum.txt.gpg"), str(work / "sha256sum.txt"),
        )

        checksums = re.findall(
            rf"^([a-fA-F0-9]{{64}}) [ *]{re.escape(filename)}$",
            (work / "sha256sum.txt").read_text(), re.MULTILINE,
        )
        if len(checksums) != 1:
            raise RuntimeError(f"No unique signed checksum for {filename}.")
        checksum = checksums[0].lower()
        image = work / filename
        for other in all_guests():
            if other.domain == guest.domain or other.values.get("release", release) != release:
                continue
            existing = other.directory / "installer.iso"
            if not existing.is_file():
                continue
            run("cp", "--reflink=auto", "--", str(existing), str(image))
            if sha256(image) == checksum:
                print(f"Reused the verified installer from {other.name}.", flush=True)
                break
            image.unlink()
        else:
            print(f"Downloading Linux Mint {release} Xfce.", flush=True)
            download(f"{base}/{filename}", image)
            if sha256(image) != checksum:
                raise RuntimeError(f"SHA256 verification failed for {filename}.")
        image.chmod(0o644)
        image.replace(directory / "installer.iso")
        guest.values["release"] = release
        save(guest.state_file, guest.values)


def route_prefixes():
    routes = json.loads(output("ip", "-j", "-4", "route", "show", "table", "all"))
    prefixes = {
        ipaddress.IPv4Network(route["dst"], strict=False)
        for route in routes
        if route.get("dst") not in (None, "default")
    }
    # Split default routes are sometimes used to steer all traffic into a VPN.
    return {prefix for prefix in prefixes if prefix.prefixlen > 1}


def select_subnet(used):
    for second in range(63, 31, -1):
        for third in range(255, -1, -1):
            candidate = ipaddress.IPv4Network(f"10.{second}.{third}.0/24")
            if not any(candidate.overlaps(network) for network in used):
                return candidate
    raise RuntimeError("No unused guest subnet was found in 10.32.0.0/11.")


class Guest:
    def __init__(self, name, values):
        self.name = name
        self.values = values
        self.domain = values["domain"]
        self.pool = values["pool"]
        self.network = values["network"]
        self.subnet = ipaddress.IPv4Network(values["subnet"])
        token = uuid.UUID(self.network).hex[:12]
        self.bridge = f"mv{token}"
        self.table = f"mintvm_{token}"
        self.resource = f"mintvm-{token}"
        self.directory = IMAGES / self.resource

    @property
    def state_file(self):
        return STATE / f"{self.name}.json"

    @property
    def gateway(self):
        return str(self.subnet[1])

    def network_xml(self):
        return f"""<network xmlns:dnsmasq='http://libvirt.org/schemas/network/dnsmasq/1.0'>
  <name>{self.resource}</name>
  <uuid>{self.network}</uuid>
  <forward mode='nat'/>
  <bridge name='{self.bridge}' stp='off'/>
  <dns enable='no'/>
  <ip address='{self.gateway}' prefix='24'>
    <dhcp><range start='{self.subnet[10]}' end='{self.subnet[50]}'/></dhcp>
  </ip>
  <dnsmasq:options>
    <dnsmasq:option value='dhcp-option=option:dns-server,1.1.1.1,9.9.9.9'/>
  </dnsmasq:options>
</network>"""

    def firewall(self, protected):
        denied = ", ".join(str(prefix) for prefix in ipaddress.collapse_addresses(
            [ipaddress.IPv4Network(prefix) for prefix in NONPUBLIC] + list(protected)
        ))
        return f"""table inet {self.table} {{
  set local_nets {{
    type ipv4_addr
    flags interval
    elements = {{ {denied} }}
  }}
  chain from_guest_early {{
    type filter hook prerouting priority -150; policy accept;
    iifname "{self.bridge}" ip daddr {{ {self.gateway}, 255.255.255.255 }} udp sport 68 udp dport 67 accept
    iifname "{self.bridge}" meta nfproto != ipv4 drop
    iifname "{self.bridge}" ip saddr != {self.subnet} drop
    iifname "{self.bridge}" fib daddr type local drop
    iifname "{self.bridge}" ip daddr @local_nets drop
  }}
  chain host_input {{
    type filter hook input priority -10; policy accept;
    iifname "{self.bridge}" ip daddr {{ {self.gateway}, 255.255.255.255 }} udp sport 68 udp dport 67 accept
    iifname "{self.bridge}" drop
  }}
  chain host_output {{
    type filter hook output priority -10; policy accept;
    oifname "{self.bridge}" ip saddr {self.gateway} udp sport 67 udp dport 68 accept
    oifname "{self.bridge}" drop
  }}
  chain guest_forward {{
    type filter hook forward priority -10; policy accept;
    iifname "{self.bridge}" ip daddr @local_nets drop
    oifname "{self.bridge}" ip daddr {self.subnet} ct state established,related accept
    oifname "{self.bridge}" drop
  }}
}}
"""

    def define_pool(self):
        self.directory.mkdir()
        # The registry is private, but libvirt's QEMU user must traverse this directory.
        self.directory.chmod(0o755)
        pool_xml = (
            f"<pool type='dir'><name>{self.resource}</name><uuid>{self.pool}</uuid>"
            f"<target><path>{self.directory}</path></target></pool>"
        )
        run("virsh", "-c", "qemu:///system", "pool-define", "/dev/stdin",
            input_text=pool_xml)
        virsh("pool-start", self.pool)

    def define_domain(self, args):
        disk = self.directory / "system.qcow2"
        image = self.directory / "installer.iso"
        run("qemu-img", "create", "-f", "qcow2", str(disk), f"{args.disk}G")
        virsh("pool-refresh", self.pool)
        graphics = "spice,listen=none"
        video = "virtio"
        if args.accel:
            graphics += ",gl.enable=yes"
            video += ",model.acceleration.accel3d=yes"
        if args.render_node:
            graphics += f",gl.rendernode={args.render_node}"
        domain_xml = output(
            "env", f"XDG_CACHE_HOME={self.directory / '.cache'}",
            "virt-install", "--connect", "qemu:///system", "--name", self.name,
            "--metadata", f"uuid={self.domain}", "--memory", str(args.memory),
            "--vcpus", str(args.cores), "--virt-type", "kvm", "--boot", "uefi",
            "--osinfo", "ubuntu24.04", "--import", "--print-xml",
            "--network", f"network={self.resource},model=virtio",
            "--graphics", graphics, "--video", video,
            "--disk", f"path={disk},format=qcow2,bus=virtio,boot.order=1",
            "--disk", f"path={image},device=cdrom,bus=sata,boot.order=2",
        )
        run("virsh", "-c", "qemu:///system", "define", "/dev/stdin",
            input_text=domain_xml)

    def open_network(self):
        protected = route_prefixes()
        if any(self.subnet.overlaps(route) for route in protected):
            raise RuntimeError(f"{self.subnet} now overlaps a host route. Stop the conflicting network first.")
        if self.resource in virsh("net-list", "--all", "--name").splitlines():
            raise RuntimeError(f"A different libvirt network already uses {self.resource}.")
        if Path(f"/sys/class/net/{self.bridge}").exists():
            raise RuntimeError(f"A different interface already uses {self.bridge}.")
        if self.table in nft_tables():
            raise RuntimeError(f"A firewall table already uses {self.table}.")
        backup_forwarding()
        run("nft", "-f", "-", input_text=self.firewall(protected))
        run("virsh", "-c", "qemu:///system", "net-create", "/dev/stdin",
            input_text=self.network_xml())

    def close_network(self):
        if self.network in uuids("net-list"):
            virsh("net-destroy", self.network)
        if self.table in nft_tables():
            run("nft", "delete", "table", "inet", self.table)
        restore_forwarding()

    def start(self):
        if self.domain not in uuids("list", "--all"):
            raise RuntimeError(f"The domain for {self.name} is missing. Run teardown to clean up.")
        if self.pool not in uuids("pool-list"):
            virsh("pool-start", self.pool)
        if self.domain in uuids("list"):
            if self.network not in uuids("net-list") or self.table not in nft_tables():
                raise RuntimeError("The guest is running without its expected network setup. Stop it first.")
        else:
            self.close_network()
            try:
                self.open_network()
                print(virsh("start", self.domain))
            except (Exception, KeyboardInterrupt):
                if self.domain not in uuids("list"):
                    self.close_network()
                raise
        print(f"Open {self.name} in Virtual Machine Manager (qemu:///system).")

    def stop(self, force=False):
        if self.domain in uuids("list"):
            if force:
                virsh("destroy", self.domain)
            else:
                print(f"Waiting for {self.name} to shut down.", flush=True)
                virsh("shutdown", self.domain)
                for _ in range(40):
                    if self.domain not in uuids("list"):
                        break
                    time.sleep(1)
                else:
                    if self.domain in uuids("list"):
                        raise RuntimeError("Guest still running. Shut it down from inside Mint and retry.")
        self.close_network()

    def teardown(self, force=False):
        self.stop(force)
        if self.domain in uuids("list", "--all"):
            virsh("undefine", self.domain, "--nvram", "--managed-save",
                  "--snapshots-metadata", "--checkpoints-metadata")
        if self.pool in uuids("pool-list"):
            virsh("pool-destroy", self.pool)
        if self.pool in uuids("pool-list", "--all"):
            virsh("pool-undefine", self.pool)
        if self.directory.exists():
            shutil.rmtree(self.directory)
        # Libvirt can keep logs and DHCP records after removing a definition.
        if not self.values["existing_logs"]:
            for log in domain_logs(self.name):
                log.unlink()
        for stem in (self.resource, self.bridge):
            for suffix in ("conf", "hostsfile", "addnhosts", "leases", "status", "macs"):
                (DNSMASQ / f"{stem}.{suffix}").unlink(missing_ok=True)
        self.state_file.unlink()
        print(f"Removed {self.name}, its storage pool, installer copy, and network.")


def nft_tables():
    data = json.loads(output("nft", "-j", "list", "tables"))
    return {
        entry["table"]["name"] for entry in data["nftables"]
        if "table" in entry and entry["table"]["family"] == "inet"
    }


def all_guests():
    return [Guest(path.stem, json.loads(path.read_text())) for path in STATE.glob("*.json")]


def domain_logs(name):
    return [
        path for path in Path("/var/log/libvirt/qemu").glob(f"{name}.log*")
        if re.fullmatch(rf"{re.escape(name)}\.log(?:\.\d+(?:\.gz)?)?", path.name)
    ]


def backup_forwarding():
    if FORWARDING.exists() and FORWARDING.read_text() != BOOT_ID.read_text():
        FORWARDING.unlink()
    if IP_FORWARD.read_text().strip() == "0" and not FORWARDING.exists():
        FORWARDING.write_text(BOOT_ID.read_text())


def restore_forwarding():
    if not FORWARDING.exists():
        return
    if FORWARDING.read_text() != BOOT_ID.read_text():
        FORWARDING.unlink()
        return
    active = uuids("net-list")
    if active & {guest.network for guest in all_guests()}:
        return
    if IP_FORWARD.read_text().strip() == "1":
        if active:
            print("IPv4 forwarding remains enabled because another libvirt network is active.",
                  file=sys.stderr)
        else:
            IP_FORWARD.write_text("0\n")
    FORWARDING.unlink()


def create(args):
    if (STATE / f"{args.name}.json").exists():
        raise RuntimeError(f"{args.name} is already managed. Use start or choose another name.")
    if args.name in virsh("list", "--all", "--name").splitlines():
        raise RuntimeError(f"A libvirt domain named {args.name} already exists.")
    if platform.machine() != "x86_64" or not Path("/dev/kvm").is_char_device():
        raise RuntimeError("Linux Mint Xfce needs an x86-64 host with /dev/kvm available.")
    if args.render_node and not Path(args.render_node).is_char_device():
        raise RuntimeError(f"Render device {args.render_node} is unavailable.")
    used = route_prefixes() | {guest.subnet for guest in all_guests()}
    values = {kind: str(uuid.uuid4()) for kind in ("domain", "pool", "network")}
    values["subnet"] = str(select_subnet(used))
    values["existing_logs"] = bool(domain_logs(args.name))
    guest = Guest(args.name, values)
    if guest.directory.exists():
        raise RuntimeError(f"Storage path {guest.directory} already exists.")
    save(guest.state_file, values)
    try:
        guest.define_pool()
        download_iso(guest)
        # virt-install may inspect the network while generating XML.
        guest.open_network()
        guest.define_domain(args)
        print(virsh("start", guest.domain))
    except (Exception, KeyboardInterrupt):
        print(f"Creation failed. Removing resources created for {guest.name}.", file=sys.stderr)
        try:
            guest.teardown()
        except (Exception, KeyboardInterrupt) as cleanup_error:
            print(f"Cleanup interrupted ({cleanup_error}). Run teardown again.", file=sys.stderr)
        raise
    print(f"Open {guest.name} in Virtual Machine Manager (qemu:///system) to install Mint.")


def positive(value):
    if not value.isascii() or not value.isdecimal() or not 1 <= int(value) <= 1048576:
        raise argparse.ArgumentTypeError("expected an integer between 1 and 1048576")
    return int(value)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    new = commands.add_parser("create", help="download Mint, define and start a guest")
    new.add_argument("--memory", type=positive, default=4096, help="memory in MiB (default 4096)")
    new.add_argument("--cores", type=positive, default=2, help="vCPU count (default 2)")
    new.add_argument("--disk", type=positive, default=30, help="disk capacity in GiB (default 30)")
    new.add_argument("--accel", action="store_true", help="enable SPICE OpenGL and Virtio 3D")
    new.add_argument("--render-node", help="optional /dev/dri/renderD device for 3D")
    start = commands.add_parser("start", help="restore transient networking and boot a guest")
    stop = commands.add_parser("stop", help="shut down a guest and remove its live network")
    remove = commands.add_parser("teardown", help="permanently delete a managed guest and its files")
    remove.add_argument("--force", action="store_true", help="power off immediately if still running")
    for command in (new, start, stop, remove):
        command.add_argument("name")
    args = parser.parse_args()
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,39}", args.name):
        parser.error("use 1–40 lowercase ASCII letters, digits or hyphens, starting with a letter or digit")
    if args.action == "create" and args.render_node:
        if not args.accel or not re.fullmatch(r"/dev/dri/renderD[0-9]+", args.render_node):
            parser.error("--render-node requires --accel and an absolute /dev/dri/renderD path")
    if os.geteuid() != 0:
        parser.error("run through mint-vm.sh so it can request sudo")
    required = ["virsh", "nft"]
    if args.action in ("create", "start"):
        required.append("ip")
    if args.action == "create":
        required += ["curl", "gpg", "gpgv", "qemu-img", "virt-install"]
    missing = [command for command in required if not shutil.which(command)]
    if missing:
        parser.error(f"missing commands: {', '.join(missing)}. See the VM setup in README.md.")

    os.umask(0o077)
    try:
        descriptor = os.open(LOCK, os.O_CREAT | os.O_WRONLY | os.O_NOFOLLOW, 0o600)
        with os.fdopen(descriptor, "a") as lock:
            metadata = os.fstat(lock.fileno())
            if metadata.st_uid != 0 or metadata.st_nlink != 1 or not stat.S_ISREG(metadata.st_mode):
                raise RuntimeError(f"Invalid lock file {LOCK}.")
            fcntl.flock(lock, fcntl.LOCK_EX)
            STATE.mkdir(mode=0o700, exist_ok=True)
            try:
                if args.action == "create":
                    create(args)
                else:
                    path = STATE / f"{args.name}.json"
                    if path.exists():
                        guest = Guest(args.name, json.loads(path.read_text()))
                        if args.action == "teardown":
                            guest.teardown(args.force)
                        elif args.action == "start":
                            guest.start()
                        else:
                            guest.stop()
                            print(f"Stopped {guest.name} and removed its live network.")
                    elif args.action == "teardown":
                        print(f"No managed VM named {args.name} to remove.")
                    else:
                        raise RuntimeError(f"No managed VM named {args.name}.")
            finally:
                if not any(STATE.iterdir()):
                    STATE.rmdir()
    except (RuntimeError, ValueError, OSError, subprocess.SubprocessError, KeyboardInterrupt) as error:
        print(f"VM operation failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
