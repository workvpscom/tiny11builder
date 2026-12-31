#!/bin/bash
# Print the archive of the one backup that passed (result.txt is BACKUP_PASS). Usage: archive-path.sh <release-dir>
set -Eeuo pipefail
[ $# -eq 1 ] || { echo "usage: archive-path.sh <release-dir>" >&2; exit 2; }
FOUND=''
for result in "$1"/backup-*/result.txt; do
  if [ -f "$result" ] && [ "$(cat "$result")" = BACKUP_PASS ]; then
    [ -z "$FOUND" ] || { echo "archive-path.sh: more than one passed backup in $1" >&2; exit 1; }
    FOUND=$(cat "${result%/*}/archive.path")
  fi
done
[ -n "$FOUND" ] || { echo "archive-path.sh: no passed backup in $1" >&2; exit 1; }
printf '%s\n' "$FOUND"
