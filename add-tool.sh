#!/usr/bin/env bash
set -euo pipefail

if [[ ${1:-} == --help || ${1:-} == -h ]]; then
    echo 'Usage: bash add-tool.sh TOOL [INSTALLATION DETAILS OR OFFICIAL URL]'
    exit 0
fi
if [[ -z ${1:-} ]]; then
    echo 'Usage: bash add-tool.sh TOOL [INSTALLATION DETAILS OR OFFICIAL URL]' >&2
    exit 2
fi

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
codex_bin=$(command -v codex) || codex_bin="${CODEX_INSTALL_DIR:-$HOME/.local/bin}/codex"
if [[ ! -x $codex_bin ]]; then
    echo 'Install Codex CLI with bash setup.sh before using this command.' >&2
    exit 1
fi

exec "$codex_bin" "Add the following tool to this Ubuntu setup repository. Update setup.sh and README.md together. Use official installation instructions, make setup safe to rerun, and document how to verify the installation. Check Bash syntax and test the changed behavior in isolation where practical. Leave the changes for review without running the full setup on this machine.

Tool request:
$*"
