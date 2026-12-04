# Ubuntu workstation setup

This repository records how to rebuild your development setup on a fresh Ubuntu Desktop installation. The starting point is Ubuntu 26.04 LTS and the steps in [setup.txt](setup.txt).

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

The script downloads packages and installers using your internet connection. Ubuntu may ask for your password when a command uses `sudo` to make a system-wide change.

## What the script does

1. Creates `~/Code` if it is missing. This gives your repositories a consistent home.
2. Checks the Ubuntu package database for Git, curl, and CA certificates. Git clones repositories, curl downloads the Codex installer, and CA certificates let curl verify HTTPS connections. APT refreshes its package index when packages need installing. If the Snap command is missing, the script also checks for and installs Ubuntu's `snapd` package.
3. Installs Microsoft's VS Code Snap if VS Code is missing. The `--classic` option gives the editor access to your project files and development tools outside the usual Snap confinement. [VS Code Linux installation guide](https://code.visualstudio.com/docs/setup/linux)
4. Downloads the official Codex installer to a temporary file and runs it as your user after the download succeeds. The upstream installer normally puts the executable in `~/.local/bin`. The script checks the installed CLI version and removes the temporary installer when it exits. [Official Codex installation instructions](https://github.com/openai/codex#installing-and-running-codex-cli)
5. Uses Python 3 to add Bitwarden Password Manager to the system-wide Firefox policy at `/etc/firefox/policies/policies.json`, preserving other policy entries. Firefox downloads Bitwarden from Mozilla Add-ons at startup. Restart Firefox and check `about:policies` and `about:addons` to verify it. [Bitwarden deployment guide](https://bitwarden.com/help/browserext-deploy/) · [Firefox extension policy reference](https://mozilla.github.io/policy-templates/#extensionsettings)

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

## Record your next setup change

When you add a tool, find the vendor's official installation instructions and record the source. Add a step to `setup.sh` that checks whether the tool is present before installing it. In this README, explain what the tool does, what the installation changes, and how to verify it. Run `bash -n setup.sh` and test both a fresh install and a rerun, then commit the script and README changes together. Keep credentials and sign-in tokens out of the repository.
