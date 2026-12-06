#!/usr/bin/env bash
set -eu

sync_webdav="$HOME/.sync-webdav/bin/sync-webdav"
if [[ ! -x $sync_webdav ]] && installed_sync=$(type -P sync-webdav); then
    sync_webdav=$(realpath -- "$installed_sync")
fi
sync_url='http://127.0.0.1:4918/'

sync_is_running() {
    local headers
    headers=$(curl --noproxy '*' --silent --max-time 2 --dump-header - \
        --output /dev/null --request PROPFIND --header 'Depth: 0' "$sync_url") || return 1
    grep -Fqi 'realm="Sync WebDAV"' <<< "$headers"
}

stop_sync() {
    local executable_pattern daemon_pattern attempt
    executable_pattern=$(printf '%s\n' "$sync_webdav" | sed 's/[][\\.^$*+?(){}|]/\\&/g')
    daemon_pattern="^${executable_pattern}( .*)? --daemon( |$)"

    if pkill -TERM -u "$UID" -f -- "$daemon_pattern"; then
        for attempt in {1..20}; do
            if ! pgrep -u "$UID" -f -- "$daemon_pattern" >/dev/null; then
                break
            fi
            sleep 0.25
        done
    fi

    if pgrep -u "$UID" -f -- "$daemon_pattern" >/dev/null; then
        printf 'Sync WebDAV daemon did not stop.\n' >&2
        return 1
    fi
    if sync_is_running; then
        printf 'Sync WebDAV is still responding at %s.\n' "$sync_url" >&2
        return 1
    fi
    printf 'Sync WebDAV is stopped.\n'
}

case "$#" in
    0) ;;
    1)
        case "$1" in
            --stop) stop_sync; exit ;;
            -h|--help) printf 'Usage: %s [--stop]\n' "$0"; exit ;;
            *) printf 'Usage: %s [--stop]\n' "$0" >&2; exit 2 ;;
        esac
        ;;
    *) printf 'Usage: %s [--stop]\n' "$0" >&2; exit 2 ;;
esac

if sync_is_running; then
    printf 'Sync WebDAV is running at %s\n' "$sync_url"
    exit 0
fi

if [[ ! -x $sync_webdav ]]; then
    printf 'Sync WebDAV executable is missing: %s\n' "$sync_webdav" >&2
    exit 1
fi

"$sync_webdav" --daemon --allow-from none

for attempt in {1..15}; do
    if sync_is_running; then
        printf 'Sync WebDAV is running at %s\n' "$sync_url"
        exit 0
    fi
    sleep 1
done

printf 'Sync WebDAV did not respond at %s\n' "$sync_url" >&2
printf 'To diagnose startup, run: %q --allow-from none\n' "$sync_webdav" >&2
exit 1
