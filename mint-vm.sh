#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
for argument in "$@"; do
    case $argument in
        -h|--help) exec python3 -IB "$script_dir/mint-vm.py" "$@" ;;
    esac
done
if (( $# == 0 )); then
    exec python3 -IB "$script_dir/mint-vm.py" --help
fi
if (( EUID != 0 )); then
    exec sudo python3 -IB "$script_dir/mint-vm.py" "$@"
fi
exec python3 -IB "$script_dir/mint-vm.py" "$@"
