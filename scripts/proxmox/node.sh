#!/bin/bash
# Copy the Proxmox scripts to the node and run one of them there.
# Usage: NODE=root@host node.sh <script.sh> [args...]
set -Eeuo pipefail
NODE=${NODE:?set NODE in .env.local, e.g. NODE=root@pve.example}
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REMOTE_DIR=/root/tiny11-release/scripts
[ $# -ge 1 ] && [ -f "$HERE/$1" ] || { echo "usage: node.sh <script.sh> [args...]" >&2; exit 2; }

COPYFILE_DISABLE=1 tar -C "$HERE" -cf - --exclude tests --exclude __pycache__ . |
  ssh -o BatchMode=yes "$NODE" "mkdir -p $REMOTE_DIR && tar -C $REMOTE_DIR --no-same-owner -xf - 2>/dev/null"
printf -v COMMAND '%q ' bash "$REMOTE_DIR/$1" "${@:2}"
exec ssh -o BatchMode=yes -o ServerAliveInterval=30 "$NODE" "$COMMAND"
