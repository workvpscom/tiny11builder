#!/bin/bash
# shellcheck source-path=SCRIPTDIR
# Delete the test VMs, archives and password of a published release; logs and evidence are kept.
# Usage: clean-release.sh <release-dir> <dumpdir> <vmid>:<name>...
# Refuses unless <dumpdir> holds the same archive, and never touches a VM that seal.sh or accept.sh
# did not record for this release.
set -Eeuo pipefail
umask 077
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

[ $# -ge 3 ] || die "usage: clean-release.sh <release-dir> <dumpdir> <vmid>:<name>..." 2
RELEASE=$1
DUMPDIR=$2
shift 2
ARCHIVE=vzdump-qemu-windows-11-tiny.vma.zst
for vm in "$@"; do
  require_vmid_min "${vm%%:*}"
  if vm_exists "${vm%%:*}"; then
    config=$(qm config "${vm%%:*}")
    grep -qxF "name: ${vm#*:}" <<<"$config" || die "VM ${vm%%:*} is not named '${vm#*:}'"
    generation=$(vm_generation "${vm%%:*}")
    grep -qxF "${vm%%:*} $generation" "$RELEASE/vms" || die "VM ${vm%%:*} does not belong to this release"
  fi
done
[ -f "$RELEASE/$ARCHIVE" ] || die "$RELEASE/$ARCHIVE not found; nothing to clean"
[ ! "$RELEASE/$ARCHIVE" -ef "$DUMPDIR/$ARCHIVE" ] || die "$DUMPDIR is the release directory itself"
cmp "$RELEASE/$ARCHIVE" "$DUMPDIR/$ARCHIVE" || die "this release is not the published one; nothing was deleted"

for vm in "$@"; do
  id=${vm%%:*}
  vm_exists "$id" || continue
  if [ "$(qm status "$id")" != 'status: stopped' ]; then qm stop "$id"; fi
  qm destroy "$id"
done
rm -f "$RELEASE"/dump/*.vma.zst "$RELEASE/password" "$RELEASE/$ARCHIVE"
echo "Cleaned; evidence kept in $RELEASE"
