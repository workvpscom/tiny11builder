#!/bin/bash
# shellcheck source-path=SCRIPTDIR
# Create the source VM and boot it from the ISO, answering "Press any key to boot from CD".
# Usage: boot-source.sh <vmid> <iso-volid>
# Windows Setup then waits for the operator: license, Custom install, 20 GB disk.
set -Eeuo pipefail
umask 077
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

[ $# -eq 2 ] || die "usage: boot-source.sh <vmid> <iso-volid>" 2
bash "$HERE/create-source-vm.sh" "$1" "$2"
qm start "$1"
for _ in $(seq 1 12); do sleep 1; qm sendkey "$1" ret; done
cat <<NEXT
VM $1 is starting Windows Setup. In the Proxmox console of VM $1:
  Next > Install now > "I don't have a product key" (if asked) > accept the license > Custom > 20 GB disk > Next.
Do not press a key on later reboots. The VM installs, seals itself and powers off.
NEXT
