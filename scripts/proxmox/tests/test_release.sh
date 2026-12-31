#!/bin/bash
# shellcheck source-path=SCRIPTDIR
# compress.sh, publish.sh and clean-release.sh against stubbed zstd/rclone/qm.
set -Eeuo pipefail
# shellcheck source=helpers.sh
. "$(dirname "$0")/helpers.sh"

NAME=vzdump-qemu-windows-11-tiny
hash_of() { shasum -a 256 "$1" | cut -d' ' -f1; }

# zstd stub: "compression" copies stdin; STUB_CORRUPT makes the output differ from the input.
stub_zstd() {
  cat >"$STUB_DIR/zstd" <<'EOF2'
#!/bin/bash
echo "zstd $*" >>"$STUB_LOG"
out=''; in=''
while [ $# -gt 0 ]; do case "$1" in -o) out=$2; shift ;; -*) ;; *) in=$1 ;; esac; shift; done
if [ -n "$out" ]; then cat >"$out"; if [ -n "$STUB_CORRUPT" ]; then echo bad >>"$out"; fi; else cat "$in"; fi
EOF2
  export STUB_CORRUPT=''
}

# rclone stub: a remote is a local directory.
stub_rclone() {
  cat >"$STUB_DIR/rclone" <<'EOF2'
#!/bin/bash
echo "rclone $*" >>"$STUB_LOG"
c=$1; shift; a=()
for x in "$@"; do case "$x" in --*) ;; *) a+=("$x") ;; esac; done
case "$c" in
  lsf) ls "${a[0]}" ;;
  hashsum) if [ -d "${a[1]}" ]; then cd "${a[1]}" && shasum -a 256 *.vma.zst; else shasum -a 256 "${a[1]}"; fi ;;
  copyto) cp "${a[0]}" "${a[1]}"; if [ -n "$STUB_BAD_UPLOAD" ]; then echo bad >>"${a[1]}"; fi ;;
  moveto) mv "${a[0]}" "${a[1]}" ;;
esac
EOF2
  chmod +x "$STUB_DIR/rclone"
  export STUB_BAD_UPLOAD=''
}

new_case compress-identical
stub_zstd; echo data >"$WORK/in.vma.zst"
run bash "$SCRIPTS/compress.sh" "$WORK/in.vma.zst" "$WORK/out.vma.zst"
assert_rc 0; assert_file "$WORK/out.vma.zst"; assert_no_file "$WORK/out.vma.zst.partial"; assert_logged '--ultra -22'

new_case compress-corrupt-output-is-not-published
stub_zstd; STUB_CORRUPT=1; echo data >"$WORK/in.vma.zst"
run bash "$SCRIPTS/compress.sh" "$WORK/in.vma.zst" "$WORK/out.vma.zst"
assert_rc_nonzero; assert_no_file "$WORK/out.vma.zst"; assert_file "$WORK/in.vma.zst"

new_case compress-refuses-existing-output
stub_zstd; echo data >"$WORK/in.vma.zst"; echo keep >"$WORK/out.vma.zst"
run bash "$SCRIPTS/compress.sh" "$WORK/in.vma.zst" "$WORK/out.vma.zst"
assert_rc 2; assert_eq "$(cat "$WORK/out.vma.zst")" keep

publish_case() {
  new_case "$1"; stub_rclone
  mkdir "$WORK/dump" "$WORK/remote"
  echo new >"$WORK/new.vma.zst"
  hash_of "$WORK/new.vma.zst" >"$WORK/accepted.sha256"
  echo old >"$WORK/dump/$NAME.vma.zst"; echo old >"$WORK/remote/$NAME.vma.zst"
}
publish() { run bash "$SCRIPTS/publish.sh" "$WORK/new.vma.zst" v3 "$WORK/dump" "$WORK/remote"; }

publish_case publish-rotates-both-places
publish
assert_rc 0
for d in dump remote; do
  assert_eq "$(cat "$WORK/$d/$NAME.vma.zst")" new; assert_eq "$(cat "$WORK/$d/$NAME-v3.vma.zst")" old
done
for f in "$NAME" "$NAME-v3"; do assert_eq "$(cat "$WORK/dump/$f.vma.zst.sha256")" "$(hash_of "$WORK/dump/$f.vma.zst")  $f.vma.zst"; done
publish
assert_rc 0; assert_eq "$(cat "$WORK/remote/$NAME-v3.vma.zst")" old

publish_case publish-refuses-an-archive-without-acceptance
rm "$WORK/accepted.sha256"; publish
assert_rc_nonzero; assert_not_logged '^rclone copyto'; assert_eq "$(cat "$WORK/dump/$NAME.vma.zst")" old

publish_case publish-refuses-an-archive-other-than-the-accepted-one
echo changed >"$WORK/new.vma.zst"; publish
assert_rc_nonzero; assert_not_logged '^rclone copyto'; assert_eq "$(cat "$WORK/dump/$NAME.vma.zst")" old

publish_case publish-bad-upload-keeps-current
STUB_BAD_UPLOAD=1; publish
assert_rc_nonzero; assert_eq "$(cat "$WORK/remote/$NAME.vma.zst")" old; assert_eq "$(cat "$WORK/dump/$NAME.vma.zst")" old

publish_case publish-never-overwrites-a-rollback-copy
echo older >"$WORK/remote/$NAME-v3.vma.zst"; publish
assert_rc_nonzero; assert_eq "$(cat "$WORK/remote/$NAME-v3.vma.zst")" older; assert_eq "$(cat "$WORK/remote/$NAME.vma.zst")" old

publish_case publish-finishes-an-interrupted-rotation
mv "$WORK/remote/$NAME.vma.zst" "$WORK/remote/$NAME-v3.vma.zst"; publish
assert_rc 0; assert_eq "$(cat "$WORK/remote/$NAME.vma.zst")" new; assert_eq "$(cat "$WORK/remote/$NAME-v3.vma.zst")" old

clean_case() {
  new_case "$1"
  mkdir -p "$WORK/rel/dump" "$WORK/dump"
  echo new >"$WORK/rel/$NAME.vma.zst"; echo raw >"$WORK/rel/dump/a.vma.zst"; echo pw >"$WORK/rel/password"
  echo evidence >"$WORK/rel/acceptance.json"; echo new >"$WORK/dump/$NAME.vma.zst"
  echo 'vmgenid: gen-1' >>"$STUB_DIR/default.conf"; echo '9210 gen-1' >"$WORK/rel/vms"
}
clean() { run bash "$SCRIPTS/clean-release.sh" "$WORK/rel" "$WORK/dump" "$1"; }

clean_case clean-removes-vm-and-archives-but-keeps-evidence
clean 9210:tiny11-src
assert_rc 0; assert_logged '^qm destroy 9210'
assert_no_file "$WORK/rel/$NAME.vma.zst"; assert_no_file "$WORK/rel/dump/a.vma.zst"; assert_no_file "$WORK/rel/password"
assert_file "$WORK/rel/acceptance.json"; assert_file "$WORK/dump/$NAME.vma.zst"

clean_case clean-refuses-a-vm-with-another-name
clean 9210:tiny11-accept
assert_rc_nonzero; assert_not_logged '^qm destroy'; assert_file "$WORK/rel/$NAME.vma.zst"

clean_case clean-refuses-a-vm-of-another-release
echo '9210 gen-0' >"$WORK/rel/vms"; clean 9210:tiny11-src
assert_rc_nonzero; assert_not_logged '^qm destroy'; assert_file "$WORK/rel/$NAME.vma.zst"

clean_case clean-refuses-when-the-release-is-the-only-copy
run bash "$SCRIPTS/clean-release.sh" "$WORK/rel" "$WORK/rel" 9210:tiny11-src
assert_rc_nonzero; assert_not_logged '^qm destroy'; assert_file "$WORK/rel/$NAME.vma.zst"

clean_case clean-refuses-an-unpublished-archive
echo other >"$WORK/dump/$NAME.vma.zst"; clean 9210:tiny11-src
assert_rc_nonzero; assert_not_logged '^qm destroy'; assert_file "$WORK/rel/$NAME.vma.zst"

clean_case clean-refuses-low-vmid
clean 100:tiny11-src
assert_rc 2; assert_not_logged '^qm destroy'

new_case archive-path-only-accepts-a-passed-backup
mkdir -p "$WORK/backup-1"; echo /x/a.vma.zst >"$WORK/backup-1/archive.path"
run bash "$SCRIPTS/archive-path.sh" "$WORK"
assert_rc_nonzero
echo BACKUP_PASS >"$WORK/backup-1/result.txt"
run bash "$SCRIPTS/archive-path.sh" "$WORK"
assert_rc 0; assert_eq "$OUT" /x/a.vma.zst

publish_case status-reports-matching-copies
run bash "$SCRIPTS/status.sh" "$WORK/dump" "$WORK/remote"
assert_rc 0; assert_out "^MATCH $(hash_of "$WORK/dump/$NAME.vma.zst") $NAME.vma.zst"

publish_case status-fails-on-a-different-remote-copy
echo other >"$WORK/remote/$NAME.vma.zst"
run bash "$SCRIPTS/status.sh" "$WORK/dump" "$WORK/remote"
assert_rc 1; assert_out '^DIFFERENT_ON_REMOTE'

# ssh and scp stubs: the "node" is $WORK/node.
upload_case() {
  new_case "$1"; mkdir -p "$WORK/node"; echo iso >"$WORK/a.iso"; export STUB_NODE="$WORK/node" STUB_BAD_UPLOAD=''
  cat >"$STUB_DIR/ssh" <<'EOF2'
#!/bin/bash
bash -c "${!#//\/var\/lib\/vz\/template\/iso/$STUB_NODE}"
EOF2
  cat >"$STUB_DIR/scp" <<'EOF2'
#!/bin/bash
cp "$3" "$STUB_NODE/${4##*/}"; if [ -n "$STUB_BAD_UPLOAD" ]; then echo bad >>"$STUB_NODE/${4##*/}"; fi
EOF2
  chmod +x "$STUB_DIR/ssh" "$STUB_DIR/scp"
}
upload() { run env NODE=root@node bash "$SCRIPTS/upload-iso.sh" "$WORK/a.iso" v9; }
UPLOADED=node/tiny11-core-proxmox-win11-v9.iso

upload_case upload-copies-and-verifies
upload
assert_rc 0; assert_eq "$(cat "$WORK/$UPLOADED")" iso; assert_no_file "$WORK/$UPLOADED.partial"

upload_case upload-bad-copy-is-removed
STUB_BAD_UPLOAD=1; upload
assert_rc_nonzero; assert_no_file "$WORK/$UPLOADED"; assert_no_file "$WORK/$UPLOADED.partial"

upload_case upload-never-replaces-an-iso
echo keep >"$WORK/$UPLOADED"; upload
assert_rc_nonzero; assert_eq "$(cat "$WORK/$UPLOADED")" keep

summary test_release
