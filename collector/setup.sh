#!/bin/sh
# Installs or removes the root-owned keyboard and pointing companion. Run Cargo as an ordinary user before setup.

set -eu
collector=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
program=/usr/local/libexec/digital-activity-collector
socket=digital-activity-keyboard.socket
service=digital-activity-keyboard@.service
rules=71-digital-activity-keyboard.rules
config=digital-activity-collector.conf
key=/var/lib/digital-activity-collector/identity-key

if [ "$(id -u)" -ne 0 ]; then
    printf '%s\n' 'Companion setup requires a system administrator.' >&2
    exit 1
fi

case "${1:-}" in
    install)
        account=${2:-${SUDO_USER:-}}
        binary=${3:-"$collector/target/release/digital-activity-collector"}
        if [ -z "$account" ] || ! account_id=$(id -u "$account") ||
            [ "$account_id" -eq 0 ] || [ ! -x "$binary" ]; then
            printf '%s\n' 'Supply a desktop account and a compiled release binary.' >&2
            exit 1
        fi
        for dependency in systemctl systemd-sysusers udevadm gpasswd; do
            command -v "$dependency" >/dev/null
        done
        test -x /usr/bin/setfacl
        test -x /usr/bin/getfacl
        install -Dm644 "$collector/systemd/$config" "/etc/sysusers.d/$config"
        systemd-sysusers "/etc/sysusers.d/$config"
        install -d -m0750 -o root -g digital-activity-collector "$(dirname "$key")"
        if [ ! -s "$key" ]; then
            umask 077
            dd if=/dev/urandom of="$key" bs=32 count=1 status=none
        fi
        chown root:digital-activity-collector "$key"
        chmod 0640 "$key"
        install -Dm755 "$binary" "$program.new"
        mv -f "$program.new" "$program"
        install -Dm644 "$collector/systemd/$socket" "/etc/systemd/system/$socket"
        install -Dm644 "$collector/systemd/$service" "/etc/systemd/system/$service"
        install -Dm644 "$collector/systemd/$rules" "/etc/udev/rules.d/$rules"
        case " $(id -nG "$account") " in
            *" digital-activity-users "*) ;;
            *) gpasswd -a "$account" digital-activity-users
               printf '%s\n' 'Sign out and back in to refresh desktop socket permissions.' ;;
        esac
        systemctl daemon-reload
        systemctl stop 'digital-activity-keyboard@*.service'
        udevadm control --reload-rules
        if [ -d /dev/input ]; then
            "$program" grant
        fi
        systemctl enable --now "$socket"
        ;;
    remove)
        if [ -f "/etc/systemd/system/$socket" ]; then
            systemctl disable --now "$socket"
            systemctl stop 'digital-activity-keyboard@*.service'
        fi
        rm -f "/etc/udev/rules.d/$rules"
        udevadm control --reload-rules
        if [ -x "$program" ] && [ -d /dev/input ]; then
            "$program" revoke
        fi
        rm -f "$program" "/etc/systemd/system/$socket" "/etc/systemd/system/$service" "/etc/sysusers.d/$config"
        systemctl daemon-reload
        ;;
    *)
        printf '%s\n' 'Usage: setup.sh install DESKTOP_USER [RELEASE_BINARY] | setup.sh remove' >&2
        exit 2
        ;;
esac
