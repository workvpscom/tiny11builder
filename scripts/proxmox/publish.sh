#!/bin/bash
# shellcheck source-path=SCRIPTDIR
# Publish an archive as vzdump-qemu-windows-11-tiny.vma.zst in the node dump directory and on an rclone remote.
# The archive published before is kept as vzdump-qemu-windows-11-tiny-<previous>.vma.zst and is never overwritten. The .sha256 files in the dump directory are refreshed.
# Usage: publish.sh <archive> <previous-version> <dumpdir> <remote-dir>
# Requires accepted.sha256 from accept.sh next to the archive. Safe to run again after an interruption.
set -Eeuo pipefail
umask 077
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

[ $# -eq 4 ] || die "usage: publish.sh <archive> <previous-version> <dumpdir> <remote-dir>" 2
ARCHIVE=$1
PREVIOUS=$2
DUMPDIR=$3
REMOTE=$4
[ -f "$ARCHIVE" ] || die "archive $ARCHIVE not found" 2
case "$PREVIOUS" in '' | *[!A-Za-z0-9.-]*) die "invalid previous version '$PREVIOUS'" 2 ;; esac
CURRENT=vzdump-qemu-windows-11-tiny.vma.zst
ROLLBACK=vzdump-qemu-windows-11-tiny-$PREVIOUS.vma.zst
STAGED=vzdump-qemu-windows-11-tiny.upload

local_hash() { if [ -e "$DUMPDIR/$1" ]; then sha256sum "$DUMPDIR/$1" | cut -d' ' -f1; fi; }
remote_hash() {
  local names hash
  names=$(rclone lsf "$REMOTE") || die "cannot list $REMOTE"
  grep -qxF "$1" <<<"$names" || return 0
  hash=$(rclone hashsum sha256 "$REMOTE/$1" | cut -d' ' -f1)
  [ -n "$hash" ] || die "cannot read the hash of $REMOTE/$1"
  printf '%s\n' "$hash"
}

# plan <place> <current-hash> <rollback-hash>: prints done, rotate or finish; refuses to overwrite a rollback copy.
plan() {
  if [ "$2" = "$NEW" ]; then echo 'done'
  elif [ -z "$2" ]; then echo finish
  elif [ -z "$3" ]; then echo rotate
  else die "$1 already has $ROLLBACK; refusing to overwrite it"; fi
}

NEW=$(sha256sum "$ARCHIVE" | cut -d' ' -f1)
ACCEPTED=$(dirname "$ARCHIVE")/accepted.sha256
[ -f "$ACCEPTED" ] && [ "$(cat "$ACCEPTED")" = "$NEW" ] || die "$ARCHIVE has not passed acceptance"
CUR=$(remote_hash "$CURRENT"); OLD=$(remote_hash "$ROLLBACK")
REMOTE_PLAN=$(plan "$REMOTE" "$CUR" "$OLD")
CUR=$(local_hash "$CURRENT"); OLD=$(local_hash "$ROLLBACK")
LOCAL_PLAN=$(plan "$DUMPDIR" "$CUR" "$OLD")

if [ "$REMOTE_PLAN" != 'done' ]; then
  rclone copyto --stats=30s --stats-one-line "$ARCHIVE" "$REMOTE/$STAGED"
  [ "$(remote_hash "$STAGED")" = "$NEW" ] || die "uploaded file does not match; $CURRENT on the remote is unchanged"
  if [ "$REMOTE_PLAN" = rotate ]; then rclone moveto --immutable "$REMOTE/$CURRENT" "$REMOTE/$ROLLBACK"; fi
  rclone moveto --immutable "$REMOTE/$STAGED" "$REMOTE/$CURRENT"
fi
if [ "$LOCAL_PLAN" != 'done' ]; then
  cp "$ARCHIVE" "$DUMPDIR/$STAGED"
  [ "$(local_hash "$STAGED")" = "$NEW" ] || die "local copy does not match; $DUMPDIR/$CURRENT is unchanged"
  chmod 644 "$DUMPDIR/$STAGED"
  if [ "$LOCAL_PLAN" = rotate ]; then mv -n "$DUMPDIR/$CURRENT" "$DUMPDIR/$ROLLBACK"; fi
  mv -n "$DUMPDIR/$STAGED" "$DUMPDIR/$CURRENT"
fi
[ "$(remote_hash "$CURRENT")" = "$NEW" ] || die "remote verification failed"
[ "$(local_hash "$CURRENT")" = "$NEW" ] || die "local verification failed"
for f in "$CURRENT" "$ROLLBACK"; do
  if [ -e "$DUMPDIR/$f" ]; then printf '%s  %s\n' "$(local_hash "$f")" "$f" >"$DUMPDIR/$f.sha256"; fi
done
chmod 644 "$DUMPDIR/$CURRENT.sha256"
echo "PUBLISHED $NEW $CURRENT (previous: $ROLLBACK)"
