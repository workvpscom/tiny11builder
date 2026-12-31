#!/bin/bash
# shellcheck source-path=SCRIPTDIR
# Recompress an archive with zstd --ultra -22 and prove that the content is unchanged.
# Usage: compress.sh <in.vma.zst> <out.vma.zst>     (<out> must not exist; it appears only after verification)
set -Eeuo pipefail
umask 077
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

[ $# -eq 2 ] || die "usage: compress.sh <in.vma.zst> <out.vma.zst>" 2
IN=$1
OUT=$2
PARTIAL="$OUT.partial"
[ -f "$IN" ] || die "archive $IN not found" 2
[ ! -e "$OUT" ] || die "$OUT already exists" 2
renice -n 19 $$ >/dev/null

content_hash() { zstd -dcq "$1" | sha256sum | cut -d' ' -f1; }

rm -f "$PARTIAL"
BEFORE=$(content_hash "$IN")
zstd -dcq "$IN" | zstd -q --ultra -22 -T6 --check -o "$PARTIAL"
[ "$(content_hash "$PARTIAL")" = "$BEFORE" ] || die "content of $PARTIAL differs from $IN"
mv "$PARTIAL" "$OUT"
ls -l "$IN" "$OUT"
sha256sum "$OUT"
