#!/usr/bin/env bash
# Nothing OS V8 for Pixel 10 (frankel) — experimental installer.
set -Eeuo pipefail
trap 'echo "FAILED at line $LINENO: $BASH_COMMAND. Do not reboot or switch slots blindly." >&2' ERR
fail() { echo "STOP: $*" >&2; exit 1; }
MODE="${1:---check}"
[[ "$MODE" == --check || "$MODE" == --flash ]] || fail "Usage: bash install-ubuntu.sh [--check|--flash] ARCHIVE_DIRECTORY"
[[ $# == 2 ]] || fail "Provide the directory containing the three archive parts and SHA256SUMS."
ROOT="$(cd "$2" && pwd)"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FB_BIN="${FASTBOOT_BIN:-$(type -P fastboot || true)}"
[[ -n "$FB_BIN" && -x "$FB_BIN" ]] || fail "Install current Google Android SDK Platform-Tools and put fastboot on PATH."
for cmd in sha256sum tar gzip python3 timeout; do command -v "$cmd" >/dev/null || fail "Missing $cmd"; done
echo "=== Verify archived ROM ==="
PARTS=(NothingOS-V8-frankel.tar.gz.part000 NothingOS-V8-frankel.tar.gz.part001 NothingOS-V8-frankel.tar.gz.part002)
for p in "${PARTS[@]}"; do [[ -f "$ROOT/$p" ]] || fail "Missing $p"; done
[[ -f "$ROOT/SHA256SUMS" ]] || fail "Missing archive SHA256SUMS"
(cd "$ROOT"; for p in "${PARTS[@]}"; do grep -E "^[0-9a-fA-F]{64}  ${p//./\\.}$" SHA256SUMS || exit 1; done | sha256sum -c -)
ARCHIVE_MANIFEST="$(sha256sum "$ROOT/SHA256SUMS" | cut -d" " -f1)"
echo "Archive manifest SHA256: $ARCHIVE_MANIFEST"
[[ "$ARCHIVE_MANIFEST" == 7efe249137d741db07cc30ce9916cc151fe71e43ecb0bef3b36e1b1be03133f8 ]] || fail "Unexpected V8 archive manifest."
SUP="$ROOT/NothingOS-V8-frankel-supplement.tar.gz"
[[ -f "$SUP" ]] || fail "Missing supplementary release archive."
SUP_FILES=(system_dlkm.img vendor_dlkm.img vbmeta_vendor.img pvmfw.img)
SUP_HASHES=(ebdee2dc7a88d59468bfad8335e845750e0d64b30bdecb899a1dd279fdac9498 1a2fd255e3420460902e46f134741e023ccc663f000c40416f9d94431d9808e5 0bc587d914da8506d09bfefac50841f6bb37d1852e3da5a7dc33627079ed6341 bfd7ef3326dea8f151ee3768eba15dbea730240cb04aacde4bdcda7effafe910)
echo "=== Verify supplementary images ==="
for i in "${!SUP_FILES[@]}"; do
  p="${SUP_FILES[i]}"
  hash="$(tar -xOzf "$SUP" "$p" | sha256sum | cut -d" " -f1)"
  [[ "$hash" == "${SUP_HASHES[i]}" ]] || fail "Supplement image checksum mismatch: $p"
  echo "$p: OK"
done
echo "=== Connect ONE unlocked Pixel 10 in bootloader Fastboot (Power + Volume Down) ==="
mapfile -t devices < <("$FB_BIN" devices | awk 'NF >= 2 && ($2 == "fastboot" || $2 == "fastbootd") {print $1}')
[[ ${#devices[@]} == 1 ]] || fail "Exactly one Fastboot device is required."
FB=("$FB_BIN" -s "${devices[0]}")
getvar() { local out; out="$(timeout 30 "${FB[@]}" getvar "$1" 2>&1)" || return 1; printf "%s\n" "$out" | tr -d "\r" | sed -E 's/^\(bootloader\)[[:space:]]*//' | awk -v key="$1: " 'index($0,key)==1 {print substr($0,length(key)+1); exit}'; }
[[ "$(getvar product)" == frankel ]] || fail "Not Pixel 10 frankel."
[[ "$(getvar is-userspace)" == no ]] || fail "Phone detected in fastbootd. Select Reboot to bootloader, then rerun. No partitions written."
[[ "$(getvar unlocked)" == yes ]] || fail "Unlocked bootloader required; this installer never unlocks or relocks."
BL="$(getvar version-bootloader)"
RADIO="$(getvar version-baseband)"
SLOT="$(getvar current-slot)"
SNAPSHOT="$(getvar snapshot-update-status)"
[[ -n "$BL" && -n "$RADIO" ]] || fail "Cannot identify firmware."
printf "Bootloader: %s\nBaseband: %s\nCurrent slot: %s\nSnapshot status: %s\n" "$BL" "$RADIO" "$SLOT" "$SNAPSHOT"
[[ "$SLOT" == b ]] || fail "This port currently supports slot B only. Other layouts have not been qualified."
[[ "$SNAPSHOT" == none ]] || fail "Finish pending OTA/snapshot operations first."
[[ "$BL" == deepspace-17.4-16433848 && "$RADIO" == g5400i-260818-261007-B-16536938 ]] || fail "Firmware differs from the observed Android 17 baseline."
# No running-ROM fingerprint check: bootloader Fastboot is sufficient for this preflight.
if [[ "$MODE" == --check ]]; then
  echo "Archive and observed firmware baseline match. No partition writes performed."
  echo "Fresh installation from a different ROM is experimental; matching firmware alone does not guarantee rollback compatibility."
fi
# The beta manifest pins the exact locally hardware-tested product image, not a general compatibility certification.
[[ -f "$HERE/beta-firmware.tsv" ]] || fail "Missing beta release manifest; flashing is unavailable."
row="$(awk -F "\t" -v a="$ARCHIVE_MANIFEST" -v b="$BL" -v r="$RADIO" '$1==a && $2==b && $3==r && $4=="b" && NF==6 {print $5, $6}' "$HERE/beta-firmware.tsv")"
read -r DELTA_HASH PATCHED_HASH EXTRA <<< "$row"
[[ "$DELTA_HASH" =~ ^[0-9a-f]{64}$ && "$PATCHED_HASH" =~ ^[0-9a-f]{64}$ && -z "$EXTRA" ]] || fail "No matching beta image for this configuration."
DELTA="$ROOT/product-dsds.blocks.gz"
[[ -f "$DELTA" ]] || fail "Missing beta product patch."
printf "%s  %s\n" "$DELTA_HASH" "$DELTA" | sha256sum -c -
if [[ "$MODE" == --check ]]; then
  echo "Beta patch verified; no partition writes performed."
  exit 0
fi
echo "=== Extract ROM into a new local directory ==="
WORK="$(mktemp -d "$ROOT/extracted.XXXXXX")"
printf "Extraction directory: %s\n" "$WORK"
(cd "$ROOT"; cat "${PARTS[@]}") | gzip -dc | tar --no-same-owner --no-same-permissions -xf - -C "$WORK"
ROM="$WORK/NothingOS-V8-Clean"
BOOT="$WORK/ubuntu-touch-frankel/native-port/frankel-backup-20261208-023641"
(cd "$ROM" && sha256sum -c SHA256SUMS)
(cd "$BOOT" && sha256sum -c SHA256SUMS)
# Reconstruct and verify the exact locally tested product, leaving the archive intact.
python3 "$HERE/rom-block-delta.py" apply "$ROM/images/product.img" "$DELTA" "$WORK/product-dsds.img"
printf "%s  %s\n" "$PATCHED_HASH" "$WORK/product-dsds.img" | sha256sum -c -
[[ "$(stat -c%s "$WORK/product-dsds.img")" == "$(stat -c%s "$ROM/images/product.img")" ]] || fail "Patched image size differs."
mkdir "$WORK/supplement"
for i in "${!SUP_FILES[@]}"; do
  p="${SUP_FILES[i]}"
  tar -xOzf "$SUP" "$p" > "$WORK/supplement/$p"
  printf "%s  %s\n" "${SUP_HASHES[i]}" "$WORK/supplement/$p" | sha256sum -c -
done
LOGICAL=(system product system_ext vendor system_dlkm vendor_dlkm)
PHYSICAL=(boot init_boot dtbo vendor_kernel_boot vendor_boot vbmeta vbmeta_system vbmeta_vendor)
# pvmfw is archived only; compatibility with installed pvmfw must be established separately.
logicalimage() { case "$1" in product) printf "%s\n" "$WORK/product-dsds.img";; system_dlkm|vendor_dlkm) printf "%s\n" "$WORK/supplement/$1.img";; *) printf "%s\n" "$ROM/images/$1.img";; esac; }
bootimage() { case "$1" in vendor_boot) printf "%s\n" "$ROM/images/vendor_boot.img";; vbmeta_vendor) printf "%s\n" "$WORK/supplement/vbmeta_vendor.img";; *) printf "%s\n" "$BOOT/${1}_b.img";; esac; }
for p in "${PHYSICAL[@]}"; do
  img="$(bootimage "$p")"; [[ -s "$img" ]] || fail "Missing $img"
  size="$(getvar "partition-size:${p}_b")"; [[ "$size" =~ ^(0[xX][0-9a-fA-F]+|[0-9]+)$ ]] || fail "Unknown size of ${p}_b"
  (( $(stat -c%s "$img") <= size )) || fail "Image too large for ${p}_b"
done
for p in "${LOGICAL[@]}"; do
  img="$(logicalimage "$p")"; [[ -s "$img" ]] || fail "Missing $img"
  python3 - "$img" <<'PY'
import os, sys
p=sys.argv[1]
with open(p, "rb") as f:
    if f.read(4)==bytes.fromhex("3aff26ed"): sys.exit("Sparse image unsupported by this installer.")
if os.path.getsize(p)%4096: sys.exit("Image is not block-aligned.")
PY
done
echo "EXPERIMENTAL BETA: full installation from another ROM has not been validated. All personal data will be erased. Back up files and ensure eSIM reactivation and compatible stock recovery are available."
read -r -p "Type CLEAN INSTALL to continue: " consent
[[ "$consent" == "CLEAN INSTALL" ]] || fail "Cancelled."
wait_mode() { local want="$1"; for ((i=0;i<30;i++)); do if [[ "$(getvar is-userspace || true)" == "$want" ]]; then return; fi; sleep 2; done; fail "Device did not enter expected Fastboot mode."; }
"${FB[@]}" reboot fastboot
wait_mode yes
[[ "$(getvar product)" == frankel && "$(getvar current-slot)" == b && "$(getvar snapshot-update-status)" == none ]] || fail "Device state changed."
total=0
for p in "${LOGICAL[@]}"; do
  total=$((total + $(stat -c%s "$(logicalimage "$p")")))
  [[ "$(getvar "is-logical:${p}_b")" == yes ]] || fail "Missing logical partition ${p}_b"
  current="$(getvar "partition-size:${p}_b")"; [[ "$current" =~ ^(0[xX][0-9a-fA-F]+|[0-9]+)$ ]] || fail "Unknown size of ${p}_b"
done
# Reject insufficient aggregate capacity before any partition resize. This is a necessary, not sufficient, allocation check.
for p in "${LOGICAL[@]}"; do
  other="$(getvar "partition-size:${p}_a")"
  [[ "$other" =~ ^(0[xX][0-9a-fA-F]+|[0-9]+)$ ]] || fail "Cannot establish alternate-slot allocation for $p"
  total=$((total + other))
done
super="$(getvar partition-size:super)"
[[ "$super" =~ ^(0[xX][0-9a-fA-F]+|[0-9]+)$ ]] || fail "Cannot establish super capacity"
(( total + 4194304 <= super )) || fail "Insufficient super capacity without modifying the other slot. No partition writes made."
# Shrink first; never delete another slot or snapshot to make room.
for p in "${LOGICAL[@]}"; do
  target="$(stat -c%s "$(logicalimage "$p")")"; current="$(getvar "partition-size:${p}_b")"
  if (( current > target )); then "${FB[@]}" resize-logical-partition "${p}_b" "$target"; fi
done
for p in "${LOGICAL[@]}"; do
  target="$(stat -c%s "$(logicalimage "$p")")"; current="$(getvar "partition-size:${p}_b")"
  if (( current != target )); then "${FB[@]}" resize-logical-partition "${p}_b" "$target"; fi
done
for p in "${LOGICAL[@]}"; do "${FB[@]}" flash "${p}_b" "$(logicalimage "$p")"; done
"${FB[@]}" reboot bootloader
wait_mode no
[[ "$(getvar product)" == frankel && "$(getvar current-slot)" == b && "$(getvar version-bootloader)" == "$BL" && "$(getvar version-baseband)" == "$RADIO" ]] || fail "Device state changed."
for p in "${PHYSICAL[@]}"; do "${FB[@]}" flash "${p}_b" "$(bootimage "$p")"; done
"${FB[@]}" -w
# No bootloader/radio/super metadata flash, slot switch, or relock.
echo "Flash and wipe commands completed. Boot is not yet verified."
"${FB[@]}" reboot
echo "Reboot requested. Verify Android boots and test cellular."
