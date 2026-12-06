#!/usr/bin/env bash
# Optional. Puts "ntfy-notify" on PATH with ONE symlink, nothing is copied.
# The link points at the script in this folder, so "git pull" or any edit
# is live at once and this never needs running again.
# Usage: ./install.sh [target-dir]     default: ~/.local/bin
#        sudo ./install.sh /usr/local/bin     for all users, cron and systemd
# Remove: delete the link (rm <target-dir>/ntfy-notify).
set -eu
here=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
target=${1:-$HOME/.local/bin}
mkdir -p "$target"
ln -sfn "$here/ntfy-notify" "$target/ntfy-notify"
echo "linked $target/ntfy-notify -> $here/ntfy-notify"
case ":$PATH:" in *":$target:"*) ;; *) echo "note: $target is not in PATH" ;; esac
[ -f "$here/.env" ] || echo "note: no .env yet, run: cp sample.env .env && chmod 600 .env"
