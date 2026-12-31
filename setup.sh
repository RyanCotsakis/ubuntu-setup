#!/usr/bin/env bash
set -Eeuo pipefail

if (( EUID == 0 )); then
    echo 'Run bash setup.sh as your normal user. The script uses sudo where needed.' >&2
    exit 1
fi

ID=
source /etc/os-release
if [[ $ID == linuxmint ]]; then
    echo 'For Linux Mint VM setup, run bash vm/mint-vm-setup.sh from the repository root.' >&2
    exit 1
fi
if [[ $ID != ubuntu ]]; then
    echo 'This setup script requires Ubuntu.' >&2
    exit 1
fi

step=
installer=
trap 'printf "Setup failed while %s. Fix the error above and rerun bash setup.sh.\n" "$step" >&2' ERR
trap 'if [[ -n $installer ]]; then rm -f -- "$installer"; fi' EXIT

if [[ ! -d $HOME/Code ]]; then
    step='creating ~/Code'
    echo "==> ${step}"
    mkdir -p -- "$HOME/Code"
fi

step='checking Ubuntu packages'
missing=()
packages=(git curl ca-certificates python3 flatpak libreoffice texlive-latex-base)
architecture=$(dpkg --print-architecture)
if command -v calibre >/dev/null; then
    echo 'Calibre is already installed.'
elif [[ $architecture == amd64 || $architecture == arm64 || $architecture == armhf ]]; then
    packages+=(calibre)
else
    echo 'Skipping Calibre because the Ubuntu package requires amd64, arm64, or armhf.'
fi
vm_packages=()
case $architecture in
    amd64) vm_packages=(qemu-system-x86 ovmf) ;;
    arm64) vm_packages=(qemu-system-arm qemu-efi-aarch64) ;;
    *) echo 'Skipping QEMU/KVM and Virtual Machine Manager on this architecture.' ;;
esac
if (( ${#vm_packages[@]} )); then
    vm_packages+=(qemu-utils libvirt-daemon-system libvirt-clients)
    # Ubuntu's base and hardware enablement virtualization packages conflict.
    status=$(dpkg-query -W -f='${Status}' ubuntu-virt-hwe 2>/dev/null) || status=
    if [[ $status == 'install ok installed' ]]; then
        vm_packages=("${vm_packages[@]/%/-hwe}")
    fi
    packages+=("${vm_packages[@]}" virt-manager)
fi
if [[ $architecture == amd64 ]]; then
    packages+=(gpg gpgv iproute2 nftables)
fi
if [[ $architecture == amd64 || $architecture == arm64 ]]; then
    packages+=(libglib2.0-bin gvfs-backends gvfs-fuse)
fi
docker_desktop_supported=false
if [[ $architecture == amd64 && ( $VERSION_ID == 24.04 || $VERSION_ID == 26.04 ) ]]; then
    docker_desktop_supported=true
    packages+=(pass)
fi
if [[ $architecture == amd64 ]]; then
    if (( ${VERSION_ID%%.*} >= 24 )); then
        packages+=(libfuse2t64)
    else
        packages+=(libfuse2)
    fi
fi
if ! command -v snap >/dev/null; then
    packages+=(snapd)
fi
for package in "${packages[@]}"; do
    status=$(dpkg-query -W -f='${Status}' "$package" 2>/dev/null) || status=
    if [[ $status != 'install ok installed' ]]; then
        missing+=("$package")
    fi
done
if (( ${#missing[@]} )); then
    step="refreshing the APT package index to install ${missing[*]}"
    echo "==> ${step}"
    sudo apt-get update
    step="installing Ubuntu packages (${missing[*]})"
    echo "==> ${step}"
    sudo apt-get install -y "${missing[@]}"
else
    echo 'Ubuntu packages are already installed.'
fi

step='checking virtual machine access'
setup_user=$(id -un)
vm_logout_needed=false
if (( ${#vm_packages[@]} )); then
    setup_groups=$(id -nG "$setup_user")
    active_groups=$(id -nG)
    for group in libvirt kvm; do
        if [[ " $setup_groups " != *" $group "* ]]; then
            if ! getent group "$group" >/dev/null; then
                echo "The $group group is unavailable. Check VM access as described in README.md." >&2
                continue
            fi
            step="adding $setup_user to the $group group"
            echo "==> ${step}"
            sudo usermod -aG "$group" "$setup_user"
        fi
        if [[ " $active_groups " != *" $group "* ]]; then
            vm_logout_needed=true
        fi
    done
    if [[ ! -c /dev/kvm ]]; then
        echo 'Missing /dev/kvm. Enable hardware virtualization for KVM acceleration. See README.md.' >&2
    elif [[ ! -r /dev/kvm || ! -w /dev/kvm ]]; then
        echo 'This session lacks read and write access to /dev/kvm. See README.md.' >&2
    fi
fi

step='setting up Visual Studio Code'
if command -v code >/dev/null || snap list code >/dev/null 2>&1; then
    echo 'VS Code is already installed.'
else
    if ! snap list >/dev/null; then
        echo 'The Snap service is unavailable. Check systemctl status snapd.socket and rerun setup once Snap is ready.' >&2
        exit 1
    fi
    step='installing the VS Code Snap'
    echo "==> ${step}"
    sudo snap install --classic code
fi

step='setting up Codex CLI'
codex_bin=$(command -v codex) || codex_bin="${CODEX_INSTALL_DIR:-$HOME/.local/bin}/codex"
if [[ -x $codex_bin ]]; then
    echo 'Codex is already installed.'
else
    step='downloading the official Codex installer'
    echo "==> ${step}"
    installer=$(mktemp)
    curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
        --output "$installer" https://chatgpt.com/codex/install.sh

    step='running the official Codex installer'
    echo "==> ${step}"
    CODEX_NON_INTERACTIVE=1 sh "$installer"
    rm -f -- "$installer"
    installer=
    codex_bin=$(command -v codex) || codex_bin="${CODEX_INSTALL_DIR:-$HOME/.local/bin}/codex"
fi

step='verifying Codex CLI'
"$codex_bin" --version

step='setting up NordVPN GUI'
nordvpn_restart_needed=false
status=$(dpkg-query -W -f='${Status}' nordvpn-gui 2>/dev/null) || status=
if [[ $status == 'install ok installed' ]]; then
    echo 'NordVPN GUI is already installed.'
else
    step='downloading the official NordVPN installer'
    echo "==> ${step}"
    installer=$(mktemp)
    curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
        --output "$installer" https://downloads.nordcdn.com/apps/linux/install.sh

    step='installing NordVPN GUI with the official installer'
    echo "==> ${step}"
    sh "$installer" -p nordvpn-gui
    rm -f -- "$installer"
    installer=
    nordvpn_restart_needed=true
fi

step='checking NordVPN group access'
setup_groups=$(id -nG "$setup_user")
if [[ " $setup_groups " != *' nordvpn '* ]]; then
    if ! getent group nordvpn >/dev/null; then
        step='creating the nordvpn group'
        echo "==> ${step}"
        sudo groupadd -f nordvpn
    fi
    step="adding $setup_user to the nordvpn group"
    echo "==> ${step}"
    sudo usermod -aG nordvpn "$setup_user"
    nordvpn_restart_needed=true
fi
active_groups=$(id -nG)
if [[ " $active_groups " != *' nordvpn '* ]]; then
    nordvpn_restart_needed=true
fi

firefox_policy() {
    local mode=$1
    shift
    "$@" python3 - "$mode" <<'PYTHON'
import fcntl
import json
import os
import sys
from copy import deepcopy
from pathlib import Path
from tempfile import NamedTemporaryFile

policy_file = Path('/etc/firefox/policies/policies.json')
extension_id = '{446900e4-71c2-419f-a6a7-df9c091e268b}'
bitwarden_settings = {
    'installation_mode': 'normal_installed',
    'install_url': 'https://addons.mozilla.org/firefox/downloads/latest/bitwarden-password-manager/latest.xpi',
}
toolbar_bookmarks = [
    {'Title': 'ChatGPT', 'URL': 'https://chatgpt.com/', 'Placement': 'toolbar'},
    {'Title': 'GitHub', 'URL': 'https://github.com/', 'Placement': 'toolbar'},
    {'Title': 'WhatsApp Web', 'URL': 'https://web.whatsapp.com/', 'Placement': 'toolbar'},
]


def read_policy():
    try:
        return json.loads(policy_file.read_text(encoding='utf-8'))
    except FileNotFoundError:
        return {}


def update_policy(config):
    policies = config.setdefault('policies', {})
    previous_policies = deepcopy(policies)
    bitwarden = policies.setdefault('ExtensionSettings', {}).setdefault(extension_id, {})
    bitwarden.update(bitwarden_settings)

    homepage = policies.setdefault('Homepage', {})
    homepage.update({'URL': 'about:blank', 'Locked': True})
    homepage.pop('Additional', None)
    policies['NewTabPage'] = False

    firefox_home = policies.setdefault('FirefoxHome', {})
    firefox_home.update({
        'Search': True,
        'TopSites': False,
        'SponsoredTopSites': False,
        'Highlights': False,
        'Stories': False,
        'SponsoredStories': False,
        'Weather': False,
        'Locked': True,
    })
    preferences = policies.setdefault('Preferences', {})
    # The Nova layout can hide the Firefox logo independently of the search box.
    preferences.update({
        'browser.newtabpage.activity-stream.nova.enabled': {'Value': True, 'Status': 'locked'},
        'browser.newtabpage.activity-stream.hideLogo': {'Value': True, 'Status': 'locked'},
        # The widget preference also works in Firefox 154 and 155.
        'browser.newtabpage.activity-stream.widgets.enabled': {'Value': False, 'Status': 'locked'},
    })
    policies.setdefault('SearchEngines', {})['Default'] = 'DuckDuckGo'

    # Firefox removes this toolbar button when browser profile import is disabled.
    policies['DisableProfileImport'] = True

    # Remove the entries written by the previous setup, preserving other managed links.
    managed = policies.get('ManagedBookmarks', [])
    old_links = [
        {'name': link['Title'], 'url': link['URL']}
        for link in toolbar_bookmarks
        if link['Title'] in ('ChatGPT', 'WhatsApp Web')
    ]
    remaining = [entry for entry in managed if entry not in old_links]
    if remaining != managed:
        if not remaining or remaining == [{'toplevel_name': 'Quick Links'}]:
            del policies['ManagedBookmarks']
        else:
            policies['ManagedBookmarks'] = remaining

    bookmarks = policies.setdefault('Bookmarks', [])
    setup_urls = {link['URL'].rstrip('/') for link in toolbar_bookmarks}
    other_bookmarks = [entry for entry in bookmarks if entry['URL'].rstrip('/') not in setup_urls]
    policies['Bookmarks'] = other_bookmarks + sorted(
        toolbar_bookmarks, key=lambda link: link['Title'].casefold()
    )
    return policies != previous_policies


if sys.argv[1] == 'check':
    try:
        sys.exit(3 if update_policy(read_policy()) else 0)
    except PermissionError:
        sys.exit(4)

policy_file.parent.mkdir(parents=True, exist_ok=True)

directory = os.open(policy_file.parent, os.O_RDONLY | os.O_DIRECTORY)
try:
    fcntl.flock(directory, fcntl.LOCK_EX)
    config = read_policy()
    if update_policy(config):
        with NamedTemporaryFile(mode='w', encoding='utf-8', dir=policy_file.parent, delete=False) as output:
            temporary_path = Path(output.name)
        try:
            temporary_path.write_text(json.dumps(config, indent=2) + '\n', encoding='utf-8')
            temporary_path.chmod(0o644)
            temporary_path.replace(policy_file)
            print('If Firefox is open, restart it to load the updated policy.')
        finally:
            temporary_path.unlink(missing_ok=True)
finally:
    os.close(directory)
PYTHON
}

step='checking the Firefox policy for Home, search, bookmarks, and Bitwarden'
if firefox_policy check; then
    echo 'Home, search, bookmarks, and Bitwarden are already configured for Firefox.'
else
    case $? in
        3) step='configuring Home, search, bookmarks, and Bitwarden in the system-wide Firefox policy' ;;
        4) step='checking and updating the restricted Firefox policy if needed' ;;
        *)
            echo "Setup failed while ${step}. Fix the error above and rerun bash setup.sh." >&2
            exit 1
            ;;
    esac
    echo "==> ${step}"
    firefox_policy apply sudo
fi

step='setting up Tuta Mail'
tuta_dir="$HOME/.local/opt/tuta"
tuta_app="$tuta_dir/tutanota-desktop-linux.AppImage"
if [[ $architecture != amd64 ]]; then
    echo 'Skipping Tuta Mail because this AppImage requires amd64.'
elif [[ -s $tuta_app && -x $tuta_app ]]; then
    echo 'Tuta Mail is already installed.'
else
    step='installing the Tuta Mail AppImage'
    echo "==> ${step}"
    mkdir -p -- "$tuta_dir"
    installer=$(mktemp "$tuta_dir/.tuta-download.XXXXXX")
    curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
        --output "$installer" https://app.tuta.com/desktop/tutanota-desktop-linux.AppImage
    test -s "$installer"
    chmod u+x -- "$installer"
    mv -fT -- "$installer" "$tuta_app"
    installer=
    printf 'Launch Tuta Mail with %q. Accept desktop integration if you want it in your app launcher.\n' "$tuta_app"
fi

step='checking Obsidian and Stremio Flatpaks'
flatpak_apps=(md.obsidian.Obsidian)
if [[ $architecture == amd64 || $architecture == arm64 ]]; then
    flatpak_apps+=(com.stremio.Stremio)
else
    echo 'Skipping Stremio because the Flatpak supports amd64 and arm64.'
fi
missing_apps=()
for app in "${flatpak_apps[@]}"; do
    if flatpak info "$app//stable" >/dev/null 2>&1; then
        echo "$app is already installed."
    else
        missing_apps+=("$app//stable")
    fi
done
if (( ${#missing_apps[@]} )); then
    step='configuring Flathub for the current user'
    echo "==> ${step}"
    flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

    step="installing Flathub apps (${missing_apps[*]})"
    echo "==> ${step}"
    flatpak install --user --noninteractive -y flathub "${missing_apps[@]}"
fi

step='setting up Sync WebDAV'
sync_webdav_bin=$(command -v sync-webdav) || sync_webdav_bin="$HOME/.sync-webdav/bin/sync-webdav"
if [[ $architecture != amd64 && $architecture != arm64 ]]; then
    echo 'Skipping Sync WebDAV because the official installer supports amd64 and arm64.'
else
    if [[ -x $sync_webdav_bin ]]; then
        echo 'Sync WebDAV is already installed.'
    else
        step='downloading the official Sync WebDAV installer'
        echo "==> ${step}"
        installer=$(mktemp)
        curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
            --output "$installer" https://www10.sync.com/download/webdav/install.sh

        step='running the official Sync WebDAV installer'
        echo "==> ${step}"
        sh "$installer"
        rm -f -- "$installer"
        installer=
    fi

    step='verifying Sync WebDAV'
    "$sync_webdav_bin" --version

    step='creating ~/start-sync.sh'
    sync_launcher="$HOME/start-sync.sh"
    if [[ -e $sync_launcher || -L $sync_launcher ]]; then
        echo 'Keeping the existing ~/start-sync.sh.'
    else
        installer=$(mktemp "$HOME/.start-sync.XXXXXX")
        install -m 0755 -- "$(dirname -- "${BASH_SOURCE[0]}")/start-sync.sh" "$installer"
        ln -T -- "$installer" "$sync_launcher"
        rm -f -- "$installer"
        installer=
    fi

    step='creating the ~/Sync symlink'
    sync_link="$HOME/Sync"
    sync_mount="${XDG_RUNTIME_DIR:-/run/user/$UID}/gvfs/dav:host=127.0.0.1,port=4918,ssl=false"
    if [[ -L $sync_link && $(readlink -- "$sync_link") == "$sync_mount" ]]; then
        echo 'The ~/Sync symlink is already configured.'
    elif [[ -e $sync_link || -L $sync_link ]]; then
        echo 'Skipping the Sync symlink because ~/Sync already exists and points elsewhere or is a regular file or directory.' >&2
    else
        ln -sT -- "$sync_mount" "$sync_link"
    fi
fi

step='setting up Docker Desktop'
if [[ $docker_desktop_supported == false ]]; then
    echo 'Skipping Docker Desktop because the Ubuntu package supports amd64 on Ubuntu 24.04 and 26.04 LTS.'
else
    status=$(dpkg-query -W -f='${Status}' docker-desktop 2>/dev/null) || status=
    if [[ $status == 'install ok installed' ]]; then
        echo 'Docker Desktop is already installed.'
    else
        if [[ ! -s /etc/apt/sources.list.d/docker.sources && ! -s /etc/apt/sources.list.d/docker.list ]]; then
            step='configuring the official Docker APT repository'
            echo "==> ${step}"
            if [[ ! -s /etc/apt/keyrings/docker.asc ]]; then
                installer=$(mktemp)
                curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
                    --output "$installer" https://download.docker.com/linux/ubuntu/gpg
                test -s "$installer"
                sudo install -d -m 0755 /etc/apt/keyrings
                sudo install -m 0644 -- "$installer" /etc/apt/keyrings/docker.asc
                rm -f -- "$installer"
                installer=
            fi
            sudo tee /etc/apt/sources.list.d/docker.sources >/dev/null <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: ${UBUNTU_CODENAME:-$VERSION_CODENAME}
Components: stable
Architectures: $architecture
Signed-By: /etc/apt/keyrings/docker.asc
EOF
        fi

        step='refreshing the APT package index for Docker Desktop'
        echo "==> ${step}"
        sudo apt-get update

        step='downloading the official Docker Desktop package'
        echo "==> ${step}"
        installer=$(mktemp --suffix=.deb)
        curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
            --output "$installer" https://desktop.docker.com/linux/main/amd64/docker-desktop-amd64.deb
        test -s "$installer"
        chmod a+r -- "$installer"

        case ":${XDG_CURRENT_DESKTOP:-GNOME}:" in
            *:GNOME:*|*:gnome:*)
                if [[ $VERSION_ID == 26.04 ]]; then
                    docker_desktop_prerequisite=gnome-shell-ubuntu-extensions
                else
                    docker_desktop_prerequisite=gnome-shell-extension-appindicator
                fi
                ;;
            *) docker_desktop_prerequisite=gnome-terminal ;;
        esac
        step='installing Docker Desktop with its bundled Docker Compose'
        echo "==> ${step}"
        sudo apt-get install -y --no-remove "$docker_desktop_prerequisite" "$installer"
        rm -f -- "$installer"
        installer=
    fi

    step='verifying the Docker CLI and Docker Compose'
    docker --version
    docker compose version

    if [[ ! -s "${PASSWORD_STORE_DIR:-$HOME/.password-store}/.gpg-id" ]]; then
        echo 'Before signing in to Docker Desktop, initialize pass with your GPG key. See README.md.'
    fi
fi

step='checking the Python alias in ~/.bashrc'
bashrc="$HOME/.bashrc"
python_alias="alias python='python3'"
if [[ -e $bashrc ]] && grep -Fx -- "$python_alias" "$bashrc" >/dev/null; then
    echo 'The Python alias is already configured.'
elif [[ $? -eq 1 ]]; then
    step='adding the Python alias to ~/.bashrc'
    echo "==> ${step}"
    printf '\n%s\n' "$python_alias" >> "$bashrc"
    echo 'Open a new terminal to use the Python alias.'
else
    exit 1
fi

step='configuring natural scrolling for the mouse'
mouse_schema=org.gnome.desktop.peripherals.mouse
if ! command -v gsettings >/dev/null || ! mouse_scroll=$(gsettings get "$mouse_schema" natural-scroll 2>/dev/null); then
    echo 'Skipping mouse natural scrolling because the GNOME mouse setting is unavailable.'
elif [[ $mouse_scroll == true ]]; then
    echo 'Mouse natural scrolling is already enabled.'
elif [[ -z ${DBUS_SESSION_BUS_ADDRESS:-} && ! -S ${XDG_RUNTIME_DIR:-/run/user/$EUID}/bus ]]; then
    echo 'Skipping mouse natural scrolling. Run setup from Ubuntu Terminal in your desktop session to apply it.'
else
    echo "==> ${step}"
    gsettings set "$mouse_schema" natural-scroll true
    if [[ $(gsettings get "$mouse_schema" natural-scroll) != true ]]; then
        echo 'Could not save mouse natural scrolling. Run setup from Ubuntu Terminal in your desktop session.' >&2
        exit 1
    fi
fi

step='configuring Right Alt as the Compose key'
input_schema=org.gnome.desktop.input-sources
if ! command -v gsettings >/dev/null || ! xkb_options=$(gsettings get "$input_schema" xkb-options 2>/dev/null); then
    echo 'Skipping Compose key setup because GNOME input settings are unavailable.'
elif [[ -z ${DBUS_SESSION_BUS_ADDRESS:-} && ! -S ${XDG_RUNTIME_DIR:-/run/user/$EUID}/bus ]]; then
    echo 'Skipping Compose key setup. Run setup from Ubuntu Terminal in your desktop session to apply it.'
else
    compose_options=$(python3 - "$xkb_options" <<'PYTHON'
import ast
import sys

options = ast.literal_eval(sys.argv[1].removeprefix('@as '))
compose = 'compose:ralt'
if [option for option in options if option.startswith('compose:')] != [compose]:
    options = [option for option in options if not option.startswith('compose:')]
    options.append(compose)
    print(options)
PYTHON
    )
    if [[ -z $compose_options ]]; then
        echo 'Right Alt is already configured as the Compose key.'
    else
        echo "==> ${step}"
        gsettings set "$input_schema" xkb-options "$compose_options"
        if [[ $(gsettings get "$input_schema" xkb-options) != "$compose_options" ]]; then
            echo 'Could not save the Compose key setting. Run setup from Ubuntu Terminal in your desktop session.' >&2
            exit 1
        fi
    fi
fi

step='disabling automatic mounting of removable media in GNOME'
media_schema=org.gnome.desktop.media-handling
if ! command -v gsettings >/dev/null || ! automount=$(gsettings get "$media_schema" automount 2>/dev/null); then
    echo 'Skipping removable media settings because the GNOME automount setting is unavailable.'
elif [[ $automount == false ]]; then
    echo 'GNOME automatic mounting is already disabled.'
elif [[ -z ${DBUS_SESSION_BUS_ADDRESS:-} && ! -S ${XDG_RUNTIME_DIR:-/run/user/$EUID}/bus ]]; then
    echo 'Skipping removable media settings. Run setup from Ubuntu Terminal in your desktop session to disable automatic mounting.'
else
    echo "==> ${step}"
    if ! gsettings set "$media_schema" automount false || [[ $(gsettings get "$media_schema" automount) != false ]]; then
        echo 'Could not disable GNOME automatic mounting. Check that the setting is writable from your desktop session.' >&2
        exit 1
    fi
fi

echo 'Setup complete.'
if ! command -v codex >/dev/null; then
    printf 'Codex is outside your current PATH. Run %q to open it.\n' "$codex_bin"
fi
if [[ $nordvpn_restart_needed == true ]]; then
    echo 'Sign out of Ubuntu and back in before opening NordVPN to activate group access.'
fi
if [[ $vm_logout_needed == true ]]; then
    echo 'Sign out of Ubuntu and back in to activate virtual machine group access.'
fi
