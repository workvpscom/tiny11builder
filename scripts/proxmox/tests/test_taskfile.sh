#!/bin/bash
# shellcheck source-path=SCRIPTDIR
# Dry runs of Taskfile.yaml: VERSION and the VMIDs must reach every node command.
set -Eeuo pipefail
# shellcheck source=helpers.sh
. "$(dirname "$0")/helpers.sh"
export NODE=root@pve.example REMOTE=remote:templates
R=/root/tiny11-release/v9
A=$R/vzdump-qemu-windows-11-tiny.vma.zst
dry() { run task -v -y -n -d "$SCRIPTS/../.." "$@"; }

new_case taskfile-step-1
dry vm:create VERSION=v9 SOURCE_VMID=9198
assert_rc 0; assert_out 'boot-source.sh 9198 local:iso/tiny11-core-proxmox-win11-v9.iso'

new_case taskfile-release-start
echo iso >"$WORK/my image.iso"
dry release:start VERSION=v9 ISO="$WORK/my image.iso"
assert_rc 0; assert_out "upload-iso.sh '$WORK/my image.iso' v9"; assert_out 'boot-source.sh 9110 local:iso/tiny11-core-proxmox-win11-v9.iso'
dry release:start VERSION='../x' ISO="$WORK/my image.iso"; assert_rc_nonzero
dry release:start VERSION=v9 ISO="$WORK/missing.iso"; assert_rc_nonzero

new_case taskfile-step-2
dry release:finish VERSION=v9 PREVIOUS=v3 ACCEPT_VMID=9199
assert_rc 0
assert_out "seal.sh 9110 $R$"
assert_out "archive-path.sh $R)\" $A$"
assert_out "accept.sh $A 9199 tiny11-accept $R$"
assert_out "publish.sh $A v3 /var/lib/vz/dump "

new_case taskfile-clean
dry clean VERSION=v9
assert_rc 0; assert_out "clean-release.sh $R /var/lib/vz/dump 9110:tiny11-src 9111:tiny11-accept"

new_case taskfile-version-is-required
for t in iso:upload release:start vm:create vm:seal dump:compress vm:accept clean; do dry "$t"; assert_rc_nonzero; done

new_case taskfile-rejects-unsafe-versions
for v in '' '../x' 'v4; echo PWNED' 'v4 x'; do
  for t in vm:create vm:seal dump:compress vm:accept clean; do dry "$t" VERSION="$v"; assert_rc_nonzero; done
  dry dump:publish VERSION=v9 PREVIOUS="$v"; assert_rc_nonzero
  dry release:finish VERSION="$v" PREVIOUS=v3; assert_rc_nonzero
done

summary test_taskfile
