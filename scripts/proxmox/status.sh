#!/bin/bash
# Compare the published templates on the node with the copies on the rclone remote. Changes nothing.
# Usage: status.sh <dumpdir> <remote-dir>
set -Eeuo pipefail
[ $# -eq 2 ] || { echo "usage: status.sh <dumpdir> <remote-dir>" >&2; exit 2; }
REMOTE=$(rclone hashsum sha256 "$2" --include 'vzdump-qemu-windows-11-tiny*.vma.zst')
rc=0
for f in "$1"/vzdump-qemu-windows-11-tiny*.vma.zst; do
  [ -f "$f" ] || { echo "no windows-11-tiny archive in $1" >&2; exit 1; }
  name=${f##*/}
  hash=$(sha256sum "$f" | cut -d' ' -f1)
  if grep -qxF "$hash  $name" <<<"$REMOTE"; then state=MATCH; else state=DIFFERENT_ON_REMOTE; rc=1; fi
  printf '%s %s %s %s bytes\n' "$state" "$hash" "$name" "$(wc -c <"$f" | tr -d ' ')"
done
exit "$rc"
