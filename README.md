# Ubuntu workstation setup

This repository records how to rebuild your development setup on a fresh Ubuntu Desktop installation. The starting point is Ubuntu 26.04 LTS.

## Start on a fresh machine

Open Ubuntu Terminal as your normal user. Install Git first so you can clone the repository. Replace `https://github.com/RyanCotsakis/ubuntu-setup` with the actual clone URL, including any access setup needed for a private repository.

```bash
sudo apt-get update
sudo apt-get install -y git
mkdir -p "$HOME/Code"
git clone 'https://github.com/RyanCotsakis/ubuntu-setup' "$HOME/Code/ubuntu-setup"
cd "$HOME/Code/ubuntu-setup"
bash setup.sh
```

The script downloads missing packages and installers using your internet connection. It prints the specific task before requesting elevated access. A completed setup reruns without sudo when the Firefox policy is readable. If the policy is restricted, sudo lets the script check it and update it if needed.

## What the script does

1. Creates `~/Code` if it is missing. This gives your repositories a consistent home.
2. Checks the Ubuntu package database for Git, curl, CA certificates, Python 3, Flatpak, and the LibreOffice suite. On amd64, arm64, and armhf, it also installs Calibre for ebook management from Ubuntu's Universe repository if needed. APT refreshes its package index when packages need installing. If the Snap command is missing, the script also checks for and installs Ubuntu's `snapd` package. [Ubuntu LibreOffice package](https://packages.ubuntu.com/resolute/libreoffice) · [Ubuntu Calibre package](https://packages.ubuntu.com/en/resolute/calibre)
   - On amd64 and arm64, installs [QEMU/KVM and Virtual Machine Manager](#virtual-machines) with libvirt, disk tools, and UEFI firmware. Setup adds your account to the `libvirt` and `kvm` groups if needed and checks access to `/dev/kvm`.
3. Installs Microsoft's VS Code Snap if VS Code is missing. The `--classic` option gives the editor access to your project files and development tools outside the usual Snap confinement. [VS Code Linux installation guide](https://code.visualstudio.com/docs/setup/linux)
4. Downloads the official Codex installer to a temporary file and runs it as your user after the download succeeds. The upstream installer normally puts the executable in `~/.local/bin`. The script checks the installed CLI version and removes the temporary installer when it exits. [Official Codex installation instructions](https://github.com/openai/codex#installing-and-running-codex-cli)
5. Installs NordVPN GUI if missing and adds your account to the `nordvpn` group if needed. If group access is pending, sign out of Ubuntu and back in before opening NordVPN.
6. Uses the system-wide Firefox policy at `/etc/firefox/policies/policies.json` to set a blank homepage and open blank new tabs. Searches from the address bar use DuckDuckGo by default. The policy also configures Bitwarden Password Manager, adds ChatGPT, GitHub, and WhatsApp Web directly to the bookmarks toolbar in alphabetical order, and removes the Import Bookmarks button by disabling import from other browsers. Firefox downloads Bitwarden from Mozilla Add-ons at startup. [Firefox Homepage policy](https://firefox-admin-docs.mozilla.org/reference/policies/homepage/) · [Firefox NewTabPage policy](https://firefox-admin-docs.mozilla.org/reference/policies/newtabpage/) · [Firefox SearchEngines policy](https://firefox-admin-docs.mozilla.org/reference/policies/searchengines--default/) · [Bitwarden deployment guide](https://bitwarden.com/help/browserext-deploy/) · [Firefox Bookmarks policy](https://firefox-admin-docs.mozilla.org/reference/policies/bookmarks/) · [Firefox DisableProfileImport policy](https://firefox-admin-docs.mozilla.org/reference/policies/disableprofileimport/)
7. On amd64, installs the FUSE 2 compatibility library (`libfuse2t64` on Ubuntu 26.04) and saves the official Tuta Mail AppImage as an executable under `~/.local/opt/tuta`. Rerunning setup reuses the installed AppImage. [Tuta desktop installation guide](https://tuta.com/support/howto) · [AppImage FUSE documentation](https://docs.appimage.org/user-guide/troubleshooting/fuse.html)
8. Installs the stable build of Obsidian from Flathub for your user if it is missing. [Obsidian on Flathub](https://flathub.org/en/apps/md.obsidian.Obsidian)
9. Installs Sync WebDAV for your user on amd64 and arm64 using Sync.com's official installer. The installer verifies the download and installs the executable under `~/.sync-webdav/bin`. Setup creates `~/start-sync.sh` and the `~/Sync` symlink if those paths are free. [Sync WebDAV guide for Linux](https://help.sync.com/hc/en-us/articles/51295382529043-WebDAV-Guide-for-Linux)
10. Installs the official Docker Desktop package on amd64 Ubuntu 24.04 and 26.04 LTS, using Docker's APT repository for dependencies. Docker Desktop includes the Docker CLI and `docker compose`. Setup also installs Ubuntu's `pass` package and its GPG dependencies for sign-in, even if Docker Desktop is already installed. Docker Desktop uses the same KVM access as the virtual machine tools. [Docker Desktop installation for Ubuntu](https://docs.docker.com/desktop/setup/install/linux/ubuntu/) · [Ubuntu `pass` package](https://packages.ubuntu.com/resolute/pass)
11. Adds the `python` alias for `python3` to `~/.bashrc` if needed.
12. Enables natural scrolling for the mouse in GNOME for your user. [GNOME mouse settings schema](https://github.com/GNOME/gsettings-desktop-schemas/blob/main/schemas/org.gnome.desktop.peripherals.gschema.xml.in)
13. Sets Right Alt as the Compose key in GNOME for your user and preserves other XKB options. [GNOME Compose key setting](https://help.gnome.org/system-admin-guide/keyboard-compose-key.html)

A fresh setup installs the versions currently offered by Ubuntu and the vendors. If a step fails, fix the reported problem and run `bash setup.sh` again. Completed installations are detected on the next run.

## Verify and sign in

Open a new terminal and check the tools.

```bash
git --version
curl --version
code --version
codex --version
```

If `code` is missing from your shell's PATH, check the Snap with `snap list code` and try `/snap/bin/code --version`. If Codex is missing from PATH but `"$HOME/.local/bin/codex" --version` works, add `export PATH="$HOME/.local/bin:$PATH"` to your Bash startup file, such as `~/.bashrc`, and open a new terminal.

Run `codex` directly in Ubuntu Terminal or the VS Code integrated terminal and follow the ChatGPT sign-in prompts. If you see a stdin error, run `test -t 0 && echo 'Terminal input is available'` in the same shell. If it prints nothing, open an interactive terminal and run `codex` there without piping or redirecting its input. For a headless session where browser sign-in cannot complete, enable device-code login in your ChatGPT settings if available, then run `codex login --device-auth` and follow its prompts. [Codex authentication](https://learn.chatgpt.com/docs/auth)

To use Codex inside VS Code, open the Extensions view, find OpenAI's Codex extension, install it, and sign in when prompted. [Official VS Code Marketplace listing](https://marketplace.visualstudio.com/items?itemName=openai.chatgpt)

To open Tuta Mail for the first time, run the AppImage and accept desktop integration if you want Tuta to appear in your app launcher.

```bash
"$HOME/.local/opt/tuta/tutanota-desktop-linux.AppImage"
```

### LibreOffice

Run `libreoffice --version` to verify the installation. Open **LibreOffice** from the Ubuntu app launcher or run `libreoffice` in a terminal.

### Calibre

Run `calibre --version` to verify the installation. Open **Calibre** from the Ubuntu app launcher or run `calibre` in a terminal. On first launch, choose a folder for your ebook library. [Calibre command reference](https://manual.calibre-ebook.com/generated/en/calibre.html)

### Mouse scrolling

From Ubuntu Terminal in your desktop session, check that the mouse setting returns `true`.

```bash
gsettings get org.gnome.desktop.peripherals.mouse natural-scroll
```

### Compose key for French characters

Check **Settings → Keyboard → Compose Key** for **Right Alt**, or run the following and look for `compose:ralt` in the list. The GNOME setting persists across sign-ins and works on Wayland. [GNOME special character help](https://help.gnome.org/gnome-help/tips-specialchars.html)

```bash
gsettings get org.gnome.desktop.input-sources xkb-options
```

In a text field, tap **Right Alt**, release it, then type the two keys in order:

| Keys after Right Alt | Result |
| --- | --- |
| `'` then `e` | é |
| `` ` `` then `e` | è |
| `^` then `e` | ê |
| `"` then `e` | ë |
| `,` then `c` | ç |
| `o` then `e` | œ |

### Virtual machines

If setup reports pending group access, sign out of Ubuntu and back in. The `libvirt` group lets you manage system-wide VMs. The `kvm` group gives you direct access to hardware acceleration. Run these checks as your normal user.

```bash
id -nG
test -r /dev/kvm && test -w /dev/kvm && echo 'KVM device accessible'
virsh -c qemu:///system list --all
virsh -c qemu:///system net-list --all
```

Look for both groups and the KVM message. If `/dev/kvm` is missing, check that CPU virtualization is enabled in your firmware. If Ubuntu itself runs in a VM, the host must expose nested virtualization for KVM acceleration.

An empty VM list is normal before you create a guest. Ubuntu's libvirt packages supply a `default` network for outbound access through NAT. If it is listed as inactive, run `virsh -c qemu:///system net-start default`. To start it automatically on future boots, run `virsh -c qemu:///system net-autostart default`. [Ubuntu libvirt guide](https://ubuntu.com/server/docs/how-to/virtualisation/libvirt/)

Open **Virtual Machine Manager** from the app launcher or run `virt-manager --connect qemu:///system`. Select **File → New Virtual Machine**, choose **Local install media**, and select a guest OS ISO matching your CPU architecture. Choose memory, CPU cores, and disk size, then click **Finish** to start the installer.

#### Disposable Linux Mint VMs

On amd64, `setup.sh` installs the nftables, IP routing and GnuPG tools used by the VM scripts. To use the scripts on a host that already has QEMU and Virtual Machine Manager, make sure `virt-install`, `virsh`, `nft`, `ip`, `curl`, `gpg`, `gpgv`, and `qemu-img` are available. The scripts request sudo to manage system libvirt and the guest's firewall rules. [Ubuntu virtualization guide](https://ubuntu.com/server/docs/how-to/virtualisation/libvirt/)

```bash
./mint-vm.sh create mint-work --memory 4096 --cores 2 --disk 30
./mint-vm.sh create mint-lab --memory 6144 --cores 4 --accel
```

Each `create` checks Linux Mint's stable download page and verifies the current 64-bit Xfce checksum against Mint's published signing key. It copies a matching ISO from another managed VM if one is available, using a copy-on-write clone when the filesystem supports it. Otherwise it downloads the ISO. Each guest owns its installer copy and sparse QCOW2 disk, so teardown can delete its storage pool independently. Creating another guest after all copies have been removed downloads the ISO again. Memory is in MiB and disk capacity in GiB. `--accel` enables Virtio 3D and local SPICE OpenGL. If necessary, select the host GPU with `--render-node /dev/dri/renderD128`. [Linux Mint downloads](https://linuxmint.com/download.php) · [Mint ISO verification guide](https://linuxmint-installation-guide.readthedocs.io/en/latest/verify.html)

Open the guest in **Virtual Machine Manager** on the QEMU/KVM system connection and install Mint. After installation, eject the ISO from the guest's virtual CD-ROM in the hardware details. Check that the guest can load `https://linuxmint.com/` and that it cannot connect to a known reachable service on your host or LAN. No guest account is set up until you run the Mint installer.

After installing Mint, clone this repository inside the guest or copy `mint-vm-setup.sh` into it. Open a terminal in the folder containing the script and run it as your normal Mint user. It requests sudo for system changes and can be rerun after an interrupted install.

```bash
bash mint-vm-setup.sh
```

The script targets 64-bit Intel and AMD Linux Mint guests. It installs qBittorrent and Calibre with APT, Stremio from the stable Flathub channel for your user, and the official NordVPN CLI for use on Mint Xfce. [qBittorrent package](https://packages.ubuntu.com/noble/qbittorrent) · [Calibre package](https://packages.ubuntu.com/noble/calibre) · [Stremio on Flathub](https://flathub.org/en/apps/com.stremio.Stremio) · [NordVPN for Linux](https://support.nordvpn.com/hc/en-us/articles/20196094470929-How-to-install-the-NordVPN-app-on-Linux-distributions)

| App | Verify | Open or sign in |
| --- | --- | --- |
| qBittorrent | `qbittorrent --version` | Open **qBittorrent** from the Mint menu or run `qbittorrent`. |
| Calibre | `calibre --version` | Open **Calibre** from the Mint menu or run `calibre`, then choose an ebook library folder. |
| Stremio | `flatpak info com.stremio.Stremio//stable` | Open **Stremio** from the Mint menu or run `flatpak run com.stremio.Stremio`, then sign in. |
| NordVPN | `nordvpn --version` | If prompted by setup, sign out of Mint and back in. Run `nordvpn login` and follow the browser prompts. Run `nordvpn connect`, then check the connection with `nordvpn status`. |

Each guest gets its own transient IPv4 NAT bridge. Its firewall permits host DHCP, blocks other connections between the guest and host, blocks private and other non-public destinations and host route prefixes, and allows outbound IPv4 internet traffic and related replies. DHCP hands out public DNS resolvers. IPv6 and incoming connections from other networks are blocked. The guest follows the host's network policies, including any VPN rules that apply to forwarded traffic. If you switch the host network or VPN, stop and start the guest to refresh the protected routes. [Libvirt network format](https://libvirt.org/formatnetwork.html) · [Ubuntu nftables documentation](https://documentation.ubuntu.com/security/security-features/network/firewall/nftables/)

```bash
./mint-vm.sh stop mint-work
./mint-vm.sh start mint-work
./teardown-mint-vm.sh mint-work
```

Use `start` after a host reboot to recreate the firewall and network before the guest boots. `stop` asks Mint to shut down and removes that guest's network and firewall table. **Teardown permanently deletes the guest disk**, together with its definition, UEFI state, pool, installer copy, and network rules. It requests a clean shutdown. Use `--force` only if you intend to power off an unresponsive guest. A failed operation can be followed by the same teardown command to finish cleanup. Existing storage pools and the `default` libvirt network are independent of these commands. Libvirt NAT uses host IPv4 forwarding. If libvirt needed to enable forwarding, the script restores the previous setting after the last managed network stops, provided no other libvirt network is active.

Verify cleanup with `virsh -c qemu:///system list --all`, `virsh -c qemu:///system net-list --all`, `virsh -c qemu:///system pool-list --all`, and `sudo nft list tables`. The guest name and its dedicated pool, network and firewall table should disappear. Other guests created with these scripts keep their own resources.

### Docker Desktop and Compose

Docker Desktop runs its engine in a VM and needs read and write access to `/dev/kvm`. If setup adds you to the `kvm` group, sign out of Ubuntu and back in. If `/dev/kvm` is missing, enable CPU virtualization in your firmware and follow Docker's KVM instructions. [Docker Desktop KVM requirements](https://docs.docker.com/desktop/setup/install/linux/#kvm-virtualization-support)

Open **Docker Desktop** from the Ubuntu app launcher and accept the Docker Subscription Service Agreement. Once Desktop reports that the engine is running, run these commands as your normal user.

```bash
docker --version
docker compose version
docker --context desktop-linux version
```

The last command should show both client and server details. From a project directory containing `compose.yaml`, run `docker compose up -d`. Docker Desktop selects the `desktop-linux` context when it starts. To target it explicitly, run `docker --context desktop-linux compose up -d`. [Docker Desktop launch and verification](https://docs.docker.com/desktop/setup/install/linux/ubuntu/#launch-docker-desktop)

Docker Desktop uses `pass` to store Docker credentials encrypted with GPG. Complete these steps as your normal user before signing in. [Docker Desktop sign-in on Linux](https://docs.docker.com/desktop/setup/install/linux/#signing-in-with-docker-desktop-for-linux)

1. Run `pass --version` and `gpg --version` to verify that setup installed both commands.
2. If your password store is already initialized, skip to step 4. Otherwise, run `gpg --list-secret-keys --keyid-format long` to find an existing key you can use for encryption. If you need a key, run `gpg --generate-key` and follow the prompts.
3. Run `pass init GPG_KEY_FINGERPRINT`, replacing `GPG_KEY_FINGERPRINT` with the fingerprint shown for your key. `pass` should confirm that it initialized the store.
4. Select **Sign in** in Docker Desktop, complete the browser prompts, and check that Docker Desktop shows your Docker ID. GPG may prompt for your key's passphrase when Docker accesses stored credentials.

### Obsidian

Run `flatpak info md.obsidian.Obsidian//stable` to verify the installation. Open Obsidian from Ubuntu's app launcher or run the command below. If the icon is missing after installing Flatpak for the first time, sign out of Ubuntu and sign back in.

```bash
flatpak run md.obsidian.Obsidian
```

In Obsidian, create a vault or open your existing vault folder. Run `flatpak update --user` to update apps installed for your user.

### Firefox

Restart Firefox and check that the startup tab is blank when Firefox opens to your homepage. Press **Ctrl+T** and **Alt+Home** to check that new tabs and the homepage are both blank. Search from the address bar to confirm it opens DuckDuckGo. You can also check the default engine under **Settings → Search** and the active policies at `about:policies`.

Look for **ChatGPT**, **GitHub**, and **WhatsApp Web** in that order on the bookmarks toolbar. The **Import Bookmarks** button should be gone. The old **Quick Links** folder disappears if it contained only the setup links. If the toolbar is hidden, use **View → Toolbars → Bookmarks Toolbar**. Check `about:addons` for Bitwarden, then open the extension to sign in.

Open **WhatsApp Web** from the toolbar. On your phone, open WhatsApp, choose **Linked devices** → **Link a device**, and scan the QR code shown in Firefox. [WhatsApp linked devices](https://faq.whatsapp.com/378279804439436/)

### Sync.com

Open a new terminal and run `sync-webdav --version`. If the command is missing from PATH, run `export PATH="$HOME/.sync-webdav/bin:$PATH"` in your current terminal.

Run `sync-webdav login` once and complete sign-in in your browser. Save the generated WebDAV password. [Sync WebDAV guide for Linux](https://help.sync.com/hc/en-us/articles/51295382529043-WebDAV-Guide-for-Linux)

From a terminal in your Ubuntu desktop session, run `~/start-sync.sh` to start the server in the background and mount the share through GVFS. If prompted, enter `sync` as the username and use the generated WebDAV password. Open `~/Sync` and check that it lists your Sync files. You can also connect in Ubuntu Files by pressing **Ctrl+L** and entering `dav://127.0.0.1:4918/`.

Run `~/start-sync.sh --status` to check whether the server is responding and see the local mount path. The status command exits with `1` if the server does not respond. Run `~/start-sync.sh --stop` to stop the server. After a reboot, run `~/start-sync.sh` again to start and mount it.

## Record your next setup change

With Codex CLI installed and signed in, run it from the repository root and describe the tool you want to add. Include a vendor URL or installation details if you have them.

```bash
codex 'Add ripgrep to the Ubuntu setup.'
```

Codex loads the repository's `AGENTS.md` at startup. Review the resulting changes with `git diff` before committing them. [Codex project instructions](https://learn.chatgpt.com/docs/agent-configuration/agents-md)
