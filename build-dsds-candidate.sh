#!/usr/bin/env bash
# Build a DSDS-default product image candidate from the original V8 archive.
set -Eeuo pipefail
[[ $# == 2 ]] || { echo 'Usage: bash build-dsds-candidate.sh V8_DIRECTORY OUTPUT_DIRECTORY' >&2; exit 2; }
R="$(cd "$1" && pwd)"
mkdir -p "$2"; OUT="$(cd "$2" && pwd)"
(cd "$R" && sha256sum -c SHA256SUMS)
BASE="$R/images/product.img"
DEST="$OUT/product-dsds-test.img"
[[ -f "$BASE" && ! -e "$DEST" && ! -e "$OUT/product-dsds-test.sha256" ]] || { echo "Missing source or candidate already exists; use a new output directory." >&2; exit 1; }
WORK="$(mktemp -d "$OUT/.dsds.XXXXXX")"
MNT="$WORK/mnt"; mkdir "$MNT"
cleanup() { if mountpoint -q "$MNT"; then sudo umount "$MNT" || echo "Unmount manually: $MNT" >&2; fi; }
trap cleanup EXIT
cp --reflink=auto --sparse=always "$BASE" "$WORK/product.img"
echo "Checking original filesystem copy (read-only)..."
e2fsck -fn "$WORK/product.img"
sudo mount -t ext4 -o loop,rw,nosuid,nodev,noexec "$WORK/product.img" "$MNT"
sudo python3 - "$MNT" <<'PY'
import os, pathlib, re, stat, sys
root = pathlib.Path(sys.argv[1]).resolve()
candidates = [root / "etc/build.prop", root / "build.prop"]
p = next((p for p in candidates if p.is_file() and not p.is_symlink() and p.resolve().is_relative_to(root)), None)
if p is None:
    sys.exit("No canonical product build.prop found; no candidate generated.")
print("Patching:", p.relative_to(root))
for other in candidates:
    if other != p and other.is_file() and not other.is_symlink() and re.search(rb"(?m)^[ \t]*persist\.radio\.multisim\.config[ \t]*=", other.read_bytes()):
        sys.exit("Conflicting legacy product property definition; inspect manually.")
original = p.read_bytes()
key = b"persist.radio.multisim.config"
pattern = rb"(?m)^[ \t]*" + re.escape(key) + rb"[ \t]*=[^\r\n]*"
matches = re.findall(pattern, original)
print("Old product assignments:", matches)
new = re.sub(pattern, key+b"=dsds", original) if matches else original.rstrip(b"\n")+b"\n"+key+b"=dsds\n"
if len(matches)>1: sys.exit("Multiple definitions; inspect manually.")
if re.search(rb"(?m)^\s*import\s+", original): sys.exit("Property imports present; inspect precedence manually.")
attrs = {k:os.getxattr(p,k) for k in os.listxattr(p)}
if "security.selinux" not in attrs: sys.exit("Missing expected SELinux label; inspect manually.")
st = p.stat()
with p.open("r+b") as f:
    f.write(new); f.truncate(); f.flush(); os.fsync(f.fileno())
after = p.stat()
assert (st.st_ino,st.st_uid,st.st_gid,stat.S_IMODE(st.st_mode)) == (after.st_ino,after.st_uid,after.st_gid,stat.S_IMODE(after.st_mode))
assert attrs == {k:os.getxattr(p,k) for k in os.listxattr(p)}
assert p.read_bytes() == new
print("Candidate default:", key.decode()+"=dsds")
PY
sudo umount "$MNT"
e2fsck -fn "$WORK/product.img"
[[ "$(stat -c%s "$BASE")" == "$(stat -c%s "$WORK/product.img")" ]]
mv -n "$WORK/product.img" "$DEST"
(cd "$OUT" && sha256sum product-dsds-test.img > product-dsds-test.sha256)
echo "Candidate built: $DEST"
echo "No phone changes made. AVB metadata is not regenerated; do not flash until image compatibility and verification policy have been reviewed."
