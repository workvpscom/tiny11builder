#!/bin/bash
# shellcheck source-path=SCRIPTDIR
# Wait for the source VM to power off after Sysprep, then inspect and back it up.
# Usage: seal.sh <vmid> <release-dir>
set -Eeuo pipefail
umask 077
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

[ $# -eq 2 ] || die "usage: seal.sh <vmid> <release-dir>" 2
require_vmid_min "$1"
mkdir -p "$2"
echo "Waiting for VM $1 to power off (up to 60 minutes)"
for _ in $(seq 1 240); do
  if [ "$(qm status "$1")" = 'status: stopped' ]; then break; fi
  sleep 15
done
require_stopped "$1"
record_vm "$1" "$2"
bash "$HERE/offline-inspect.sh" "$1" "$2/offline-evidence"
bash "$HERE/backup.sh" "$1" "$2"
cat "$2"/backup-*/result.txt
