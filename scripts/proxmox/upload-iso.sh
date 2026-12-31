#!/bin/bash
# Copy a built ISO to the ISO storage of the node and check its SHA-256. An existing ISO is never replaced.
# Usage: NODE=root@host upload-iso.sh <file.iso> <version>      (runs on the development machine)
set -Eeuo pipefail
NODE=${NODE:?set NODE in .env.local, e.g. NODE=root@pve.example}
[ $# -eq 2 ] && [ -f "$1" ] || { echo "usage: upload-iso.sh <file.iso> <version>" >&2; exit 2; }
case "$2" in '' | *[!A-Za-z0-9.-]*) echo "invalid version '$2'" >&2; exit 2 ;; esac
ISO=/var/lib/vz/template/iso/tiny11-core-proxmox-win11-$2.iso
node() { ssh -o BatchMode=yes "$NODE" "$@"; }

node "[ ! -e $ISO ] || { echo '$ISO already exists' >&2; exit 1; }"
EXPECTED=$(shasum -a 256 "$1" | cut -d' ' -f1)
trap 'node "rm -f $ISO.partial" || true' EXIT
scp -o BatchMode=yes "$1" "$NODE:$ISO.partial"
ACTUAL=$(node "sha256sum $ISO.partial | cut -d' ' -f1")
[ "$EXPECTED" = "$ACTUAL" ] || { echo "SHA-256 mismatch; the copy was deleted" >&2; exit 1; }
node "mv -n $ISO.partial $ISO"
echo "$ACTUAL  $ISO"
