#!/usr/bin/env bash
set -eu

sync_webdav="$HOME/.sync-webdav/bin/sync-webdav"
if [[ ! -x $sync_webdav ]] && installed_sync=$(type -P sync-webdav); then
    sync_webdav=$(realpath -- "$installed_sync")
fi
sync_endpoint='127.0.0.1:4918'
sync_url="http://$sync_endpoint/"
dav_url="dav://$sync_endpoint/"
sync_mount="${XDG_RUNTIME_DIR:-/run/user/$UID}/gvfs/dav:host=${sync_endpoint%:*},port=${sync_endpoint##*:},ssl=false"

sync_is_running() {
    local headers
    headers=$(curl --noproxy '*' --silent --max-time 2 --dump-header - \
        --output /dev/null --request PROPFIND --header 'Depth: 0' "$sync_url") || return 1
    grep -Fqi 'realm="Sync WebDAV"' <<< "$headers"
}

mounted_path() {
    local path
    for path in "$sync_mount" "$sync_mount",user=*; do
        if [[ -d $path ]]; then
            printf '%s\n' "$path"
            return 0
        fi
    done
    return 1
}

show_status() {
    local server_status=0 path
    if sync_is_running; then
        printf 'Sync WebDAV is running at %s\n' "$sync_url"
    else
        printf 'Sync WebDAV is not responding at %s\n' "$sync_url"
        server_status=1
    fi

    if path=$(mounted_path); then
        printf 'Mounted at %s\n' "$path"
    else
        printf 'No local GVFS mount found. Expected %s\n' "$sync_mount"
    fi
    return "$server_status"
}

mount_sync() {
    local path attempt
    if ! path=$(mounted_path); then
        printf 'Mounting %s Use the username sync and your generated WebDAV password if prompted.\n' "$dav_url"
        if ! gio mount "$dav_url" && ! path=$(mounted_path); then
            printf 'Could not mount Sync WebDAV. Run this from your Ubuntu desktop session or open %s in Files.\n' "$dav_url" >&2
            return 1
        fi

        for attempt in {1..8}; do
            if path=$(mounted_path); then
                break
            fi
            sleep 0.25
        done
        if [[ -z $path ]]; then
            printf 'GVFS did not expose the mount at %s\n' "$sync_mount" >&2
            return 1
        fi
    fi
    printf 'Mounted at %s\n' "$path"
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

usage() {
    printf 'Usage: %s [--status | --stop]\n' "$0"
}

case "$#" in
    0) ;;
    1)
        case "$1" in
            --status) show_status; exit ;;
            --stop) stop_sync; exit ;;
            -h|--help) usage; exit ;;
            *) usage >&2; exit 2 ;;
        esac
        ;;
    *) usage >&2; exit 2 ;;
esac

if sync_is_running; then
    printf 'Sync WebDAV is running at %s\n' "$sync_url"
    mount_sync
    exit
fi

if [[ ! -x $sync_webdav ]]; then
    printf 'Sync WebDAV executable is missing: %s\n' "$sync_webdav" >&2
    exit 1
fi

"$sync_webdav" --daemon --allow-from none

for attempt in {1..15}; do
    if sync_is_running; then
        printf 'Sync WebDAV is running at %s\n' "$sync_url"
        mount_sync
        exit
    fi
    sleep 1
done

printf 'Sync WebDAV did not respond at %s\n' "$sync_url" >&2
printf 'To diagnose startup, run: %q --allow-from none\n' "$sync_webdav" >&2
exit 1
