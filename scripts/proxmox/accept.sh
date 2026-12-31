#!/bin/bash
# shellcheck source-path=SCRIPTDIR
# Restore an archive to a new VM, boot it with cloud-init (DHCP) and run acceptance-body.ps1 until it passes.
# Usage: accept.sh <archive> <vmid> <name> <release-dir>
# The generated Administrator password is stored in <release-dir>/password, the last result in acceptance.json.
# A pass writes the archive hash to accepted.sha256, which publish.sh requires.
set -Eeuo pipefail
umask 077
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

[ $# -eq 4 ] || die "usage: accept.sh <archive> <vmid> <name> <release-dir>" 2
ARCHIVE=$1
VMID=$2
NAME=$3
RELEASE=$4
READY_ATTEMPTS=20
rm -f "$RELEASE/accepted.sha256"
ARCHIVE_HASH=$(sha256sum "$ARCHIVE" | cut -d' ' -f1)
bash "$HERE/restore-accept.sh" "$ARCHIVE" "$VMID" "$NAME" >"$RELEASE/restore.log"
record_vm "$VMID" "$RELEASE"
printf 'Aa1-%s\n' "$(openssl rand -hex 10)" >"$RELEASE/password"
qm set "$VMID" --ciuser Administrator --cipassword "$(cat "$RELEASE/password")" --ipconfig0 ip=dhcp >/dev/null
qm start "$VMID"

run_acceptance() {
  { printf '$ProgressPreference="SilentlyContinue";$AcceptancePassword="%s"\n' "$(cat "$RELEASE/password")"; cat "$HERE/acceptance-body.ps1"; } |
    qm guest exec "$VMID" --pass-stdin 1 --timeout 180 -- powershell -NoProfile -ExecutionPolicy Bypass \
      -Command '[Console]::In.ReadToEnd() | Invoke-Expression' >"$RELEASE/acceptance.json" 2>"$RELEASE/acceptance.err"
}

for attempt in $(seq 1 "$READY_ATTEMPTS"); do
  sleep 30
  if run_acceptance && python3 "$HERE/check_acceptance.py" "$RELEASE/acceptance.json" >"$RELEASE/acceptance.txt" 2>&1; then
    cat "$RELEASE/acceptance.txt"
    echo "$ARCHIVE_HASH" >"$RELEASE/accepted.sha256"
    echo "VM $VMID is running; password: $RELEASE/password"
    exit 0
  fi
  echo "Not ready yet ($attempt/$READY_ATTEMPTS)"
done
cat "$RELEASE/acceptance.err" "$RELEASE/acceptance.txt" >&2 || true
die "acceptance did not pass; VM $VMID is kept for diagnosis"
