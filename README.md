# Ubuntu workstation setup

This repository records how to rebuild your development setup on a fresh Ubuntu Desktop installation. The starting point is Ubuntu 26.04 LTS.

## Start on a fresh machine

Open Ubuntu Terminal as your normal user. Install Git first so you can clone the repository. Replace `<repository-url>` with the actual clone URL, including any access setup needed for a private repository.

```bash
sudo apt-get update
sudo apt-get install -y git
mkdir -p "$HOME/Code"
git clone '<repository-url>' "$HOME/Code/ubuntu-setup"
cd "$HOME/Code/ubuntu-setup"
bash setup.sh
```

The script downloads missing packages and installers using your internet connection. It prints the specific task before requesting elevated access. A completed setup reruns without sudo when the Firefox policy is readable. If the policy is restricted, sudo lets the script check it and update it if needed.

## What the script does

1. Creates `~/Code` if it is missing. This gives your repositories a consistent home.
2. Checks the Ubuntu package database for Git, curl, CA certificates, Python 3, and Flatpak. APT refreshes its package index when packages need installing. If the Snap command is missing, the script also checks for and installs Ubuntu's `snapd` package.
3. Installs Microsoft's VS Code Snap if VS Code is missing. The `--classic` option gives the editor access to your project files and development tools outside the usual Snap confinement. [VS Code Linux installation guide](https://code.visualstudio.com/docs/setup/linux)
4. Downloads the official Codex installer to a temporary file and runs it as your user after the download succeeds. The upstream installer normally puts the executable in `~/.local/bin`. The script checks the installed CLI version and removes the temporary installer when it exits. [Official Codex installation instructions](https://github.com/openai/codex#installing-and-running-codex-cli)
5. Installs NordVPN GUI if missing and adds your account to the `nordvpn` group if needed. If group access is pending, sign out of Ubuntu and back in before opening NordVPN.
6. Uses the system-wide Firefox policy at `/etc/firefox/policies/policies.json` to open blank new tabs and show a search box on Home with shortcuts, widgets, and stories hidden. DuckDuckGo is the default for both the search box and the address bar. The policy also configures Bitwarden Password Manager, adds ChatGPT and WhatsApp Web directly to the bookmarks toolbar in alphabetical order, and removes the Import Bookmarks button by disabling import from other browsers. Firefox downloads Bitwarden from Mozilla Add-ons at startup. [Firefox NewTabPage policy](https://firefox-admin-docs.mozilla.org/reference/policies/newtabpage/) · [Firefox Home policy](https://firefox-admin-docs.mozilla.org/reference/policies/firefoxhome/) · [Firefox SearchEngines policy](https://firefox-admin-docs.mozilla.org/reference/policies/searchengines--default/) · [Bitwarden deployment guide](https://bitwarden.com/help/browserext-deploy/) · [Firefox Bookmarks policy](https://firefox-admin-docs.mozilla.org/reference/policies/bookmarks/) · [Firefox DisableProfileImport policy](https://firefox-admin-docs.mozilla.org/reference/policies/disableprofileimport/)
7. On amd64, installs the FUSE 2 compatibility library (`libfuse2t64` on Ubuntu 26.04) and saves the official Tuta Mail AppImage as an executable under `~/.local/opt/tuta`. Rerunning setup reuses the installed AppImage. [Tuta desktop installation guide](https://tuta.com/support/howto) · [AppImage FUSE documentation](https://docs.appimage.org/user-guide/troubleshooting/fuse.html)
8. Installs missing stable builds of Obsidian and Stremio from Flathub for your user. Stremio publishes its current Linux release on Flathub. [Obsidian on Flathub](https://flathub.org/en/apps/md.obsidian.Obsidian) · [Stremio on Flathub](https://flathub.org/en/apps/com.stremio.Stremio)
9. Installs Sync WebDAV for your user on amd64 and arm64 using Sync.com's official installer. The installer verifies the download and installs the executable under `~/.sync-webdav/bin`. [Sync WebDAV guide for Linux](https://help.sync.com/hc/en-us/articles/51295382529043-WebDAV-Guide-for-Linux)
10. Adds the `python` alias for `python3` to `~/.bashrc` if needed.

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

### Obsidian and Stremio

Open either app from Ubuntu's app launcher or use these commands. If the icons are missing after installing Flatpak for the first time, sign out of Ubuntu and sign back in.

```bash
flatpak run md.obsidian.Obsidian
flatpak run com.stremio.Stremio
```

In Obsidian, create a vault or open your existing vault folder. Run `flatpak update --user` to update apps installed for your user.

### Add Torrentio to Stremio

1. Open Stremio and sign in to the account you use on your other devices so the add-on syncs.
2. In your browser, choose your providers, sorting, quality limits, and optional debrid service, or keep the defaults. [Torrentio configuration](https://torrentio.strem.fun/configure)
3. Click **Install** on the configuration page and approve the browser prompt to open Stremio.
4. Click **Install** in Stremio and look for Torrentio under **Add-ons**. [Stremio add-on help](https://stremio.zendesk.com/hc/en-us/articles/360021348391-How-to-install-uninstall-Add-ons)

If the browser link fails to open Stremio, use **Copy Link** on the configuration page and paste it into the search field in Stremio's **Add-ons** tab. Confirm **Install** there. Keep configured links that contain debrid credentials private.

### Firefox

Restart Firefox. Press **Ctrl+T** to check that new tabs are blank. Press **Alt+Home** to check that the homepage shows a search box with shortcuts, widgets, and stories hidden. Search once from the homepage and once from the address bar. Both searches should open DuckDuckGo. You can also check the default engine under **Settings → Search** and the active policies at `about:policies`.

Look for **ChatGPT** followed by **WhatsApp Web** directly on the bookmarks toolbar. The **Import Bookmarks** button should be gone. The old **Quick Links** folder disappears if it contained only the setup links. If the toolbar is hidden, use **View → Toolbars → Bookmarks Toolbar**. Check `about:addons` for Bitwarden, then open the extension to sign in.

Open **WhatsApp Web** from the toolbar. On your phone, open WhatsApp, choose **Linked devices** → **Link a device**, and scan the QR code shown in Firefox. [WhatsApp linked devices](https://faq.whatsapp.com/378279804439436/)

### Sync.com

Open a new terminal and run `sync-webdav --version`. If the command is missing from PATH, run `export PATH="$HOME/.sync-webdav/bin:$PATH"` in your current terminal.

Run `sync-webdav login` and complete sign-in in your browser. Save the generated WebDAV password, then start the server with `sync-webdav --allow-from none`. In Ubuntu Files, open `dav://127.0.0.1:4918` and sign in as `sync` with that generated password. [Sync WebDAV guide for Linux](https://help.sync.com/hc/en-us/articles/51295382529043-WebDAV-Guide-for-Linux)

## Record your next setup change

With Codex CLI installed and signed in, run it from the repository root and describe the tool you want to add. Include a vendor URL or installation details if you have them.

```bash
codex 'Add ripgrep to the Ubuntu setup.'
```

Codex loads the repository's `AGENTS.md` at startup. Review the resulting changes with `git diff` before committing them. [Codex project instructions](https://learn.chatgpt.com/docs/agent-configuration/agents-md)
