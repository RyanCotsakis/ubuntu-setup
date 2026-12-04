#!/usr/bin/env bash
set -Eeuo pipefail

if (( EUID == 0 )); then
    echo 'Run bash setup.sh as your normal user. The script uses sudo where needed.' >&2
    exit 1
fi

ID=
source /etc/os-release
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
packages=(git curl ca-certificates python3 flatpak)
architecture=$(dpkg --print-architecture)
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
setup_user=$(id -un)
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

bitwarden_policy() {
    local mode=$1
    shift
    "$@" python3 - "$mode" <<'PYTHON'
import fcntl
import json
import os
import sys
from pathlib import Path
from tempfile import NamedTemporaryFile

policy_file = Path('/etc/firefox/policies/policies.json')
extension_id = '{446900e4-71c2-419f-a6a7-df9c091e268b}'
settings = {
    'installation_mode': 'normal_installed',
    'install_url': 'https://addons.mozilla.org/firefox/downloads/latest/bitwarden-password-manager/latest.xpi',
}


def read_policy():
    try:
        return json.loads(policy_file.read_text(encoding='utf-8'))
    except FileNotFoundError:
        return {}


def bitwarden_settings(config):
    return config.setdefault('policies', {}).setdefault(
        'ExtensionSettings', {}
    ).setdefault(extension_id, {})


def needs_update(bitwarden):
    return any(bitwarden.get(key) != value for key, value in settings.items())


if sys.argv[1] == 'check':
    try:
        sys.exit(3 if needs_update(bitwarden_settings(read_policy())) else 0)
    except PermissionError:
        sys.exit(4)

policy_file.parent.mkdir(parents=True, exist_ok=True)

directory = os.open(policy_file.parent, os.O_RDONLY | os.O_DIRECTORY)
try:
    fcntl.flock(directory, fcntl.LOCK_EX)
    config = read_policy()
    bitwarden = bitwarden_settings(config)
    if needs_update(bitwarden):
        bitwarden.update(settings)
        with NamedTemporaryFile(mode='w', encoding='utf-8', dir=policy_file.parent, delete=False) as output:
            temporary_path = Path(output.name)
        try:
            temporary_path.write_text(json.dumps(config, indent=2) + '\n', encoding='utf-8')
            temporary_path.chmod(0o644)
            temporary_path.replace(policy_file)
            print('If Firefox is open, restart it to load Bitwarden.')
        finally:
            temporary_path.unlink(missing_ok=True)
finally:
    os.close(directory)
PYTHON
}

step='checking the Firefox policy for Bitwarden'
if bitwarden_policy check; then
    echo 'Bitwarden is already configured for Firefox.'
else
    case $? in
        3) step='configuring Bitwarden in the system-wide Firefox policy' ;;
        4) step='checking the restricted Firefox policy and configuring Bitwarden if needed' ;;
        *)
            echo "Setup failed while ${step}. Fix the error above and rerun bash setup.sh." >&2
            exit 1
            ;;
    esac
    echo "==> ${step}"
    bitwarden_policy apply sudo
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
missing_apps=()
for app in md.obsidian.Obsidian com.stremio.Stremio; do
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

    step='creating the ~/Sync symlink'
    sync_link="$HOME/Sync"
    sync_mount="/run/user/$UID/gvfs/dav:host=127.0.0.1,port=4918,ssl=false"
    if [[ -L $sync_link && $(readlink -- "$sync_link") == "$sync_mount" ]]; then
        echo 'The ~/Sync symlink is already configured.'
    elif [[ -e $sync_link || -L $sync_link ]]; then
        echo 'Skipping the Sync symlink because ~/Sync already exists and points elsewhere or is a regular file or directory.' >&2
    else
        ln -sT -- "$sync_mount" "$sync_link"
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

echo 'Setup complete.'
if ! command -v codex >/dev/null; then
    printf 'Codex is outside your current PATH. Run %q to open it.\n' "$codex_bin"
fi
if [[ $nordvpn_restart_needed == true ]]; then
    echo 'Sign out of Ubuntu and back in before opening NordVPN to activate group access.'
fi
