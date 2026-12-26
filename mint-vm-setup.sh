#!/usr/bin/env bash
set -Eeuo pipefail

if (( EUID == 0 )); then
    echo 'Run bash mint-vm-setup.sh as your normal Mint user.' >&2
    exit 1
fi

ID=
source /etc/os-release
if [[ $ID != linuxmint ]]; then
    echo 'Run this script inside a Linux Mint VM.' >&2
    exit 1
fi
if [[ $(dpkg --print-architecture) != amd64 ]]; then
    echo 'This setup targets the amd64 Linux Mint guests created by mint-vm.sh.' >&2
    exit 1
fi

step='checking installed packages'
installer=
trap 'printf "Setup failed while %s. Fix the error above and rerun bash mint-vm-setup.sh.\n" "$step" >&2' ERR
trap 'if [[ -n $installer ]]; then rm -f -- "$installer"; fi' EXIT

package_installed() {
    local status
    status=$(dpkg-query -W -f='${db:Status-Status}' "$1" 2>/dev/null) && [[ $status == installed ]]
}

packages=(qbittorrent calibre flatpak)
if ! package_installed nordvpn; then
    packages+=(ca-certificates curl)
fi
missing=()
for package in "${packages[@]}"; do
    if ! package_installed "$package"; then
        missing+=("$package")
    fi
done
if (( ${#missing[@]} )); then
    step='refreshing the APT package index'
    echo "==> $step"
    sudo apt-get update

    step="installing APT packages (${missing[*]})"
    echo "==> $step"
    sudo apt-get install -y --no-remove "${missing[@]}"
fi

stremio=com.stremio.Stremio//stable
if flatpak info "$stremio" >/dev/null 2>&1; then
    echo 'Stremio is already installed.'
else
    step='configuring Flathub for the current user'
    echo "==> $step"
    flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

    step='installing Stremio from Flathub'
    echo "==> $step"
    flatpak install --user --noninteractive -y flathub "$stremio"
fi

if package_installed nordvpn; then
    echo 'NordVPN is already installed.'
else
    step='downloading the official NordVPN installer'
    echo "==> $step"
    installer=$(mktemp)
    curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
        --output "$installer" https://downloads.nordcdn.com/apps/linux/install.sh

    step='installing NordVPN CLI with the official installer'
    echo "==> $step"
    sh "$installer"
    rm -f -- "$installer"
    installer=
    if ! package_installed nordvpn; then
        echo 'The NordVPN installer did not install the nordvpn package. Review its output and rerun setup.' >&2
        exit 1
    fi
fi

step='checking NordVPN group access'
setup_user=$(id -un)
account_groups=$(id -nG "$setup_user")
if [[ " $account_groups " != *' nordvpn '* ]]; then
    step="adding $setup_user to the nordvpn group"
    echo "==> $step"
    sudo usermod -aG nordvpn "$setup_user"
fi

step='checking active group access'
active_groups=$(id -nG)
echo 'Linux Mint VM setup complete.'
if [[ " $active_groups " != *' nordvpn '* ]]; then
    echo 'Sign out of Mint and back in to activate NordVPN group access.'
fi
