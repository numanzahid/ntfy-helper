#!/usr/bin/env bash
# Put "ntfy-notify" on PATH by symlinking it. Usage: ./install.sh [target-dir]
# Default target: ~/.local/bin (use /usr/local/bin with sudo for all users).
set -eu
here=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
target=${1:-$HOME/.local/bin}
mkdir -p "$target"
ln -sfn "$here/ntfy-notify" "$target/ntfy-notify"
echo "linked $target/ntfy-notify -> $here/ntfy-notify"
if [ ! -f "$here/.env" ]; then
  cp "$here/sample.env" "$here/.env"
  chmod 600 "$here/.env"
  echo "created $here/.env from sample.env: edit it, then run: ntfy-notify --check"
fi
