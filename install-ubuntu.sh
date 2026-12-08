#!/usr/bin/env bash
# Nothing OS V8 for Pixel 10 (frankel) — experimental installer.
set -Eeuo pipefail
trap 'echo "FAILED at line $LINENO. Do not reboot or switch slots blindly." >&2' ERR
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
echo "=== Connect ONE unlocked Pixel 10 in bootloader Fastboot (Power + Volume Down) ==="
mapfile -t devices < <("$FB_BIN" devices | awk 'NF >= 2 && $2 == "fastboot" {print $1}')
[[ ${#devices[@]} == 1 ]] || fail "Exactly one Fastboot device is required."
FB=("$FB_BIN" -s "${devices[0]}")
getvar() { local out; out="$(timeout 30 "${FB[@]}" getvar "$1" 2>&1)" || return 1; printf "%s\n" "$out" | tr -d "\r" | sed -E 's/^\(bootloader\)[[:space:]]*//' | awk -v key="$1: " 'index($0,key)==1 {print substr($0,length(key)+1); exit}'; }
[[ "$(getvar product)" == frankel ]] || fail "Not Pixel 10 frankel."
[[ "$(getvar is-userspace)" == no ]] || fail "Start in bootloader Fastboot, not fastbootd."
[[ "$(getvar unlocked)" == yes ]] || fail "Unlocked bootloader required; this installer never unlocks or relocks."
BL="$(getvar version-bootloader)"
RADIO="$(getvar version-baseband)"
SLOT="$(getvar current-slot)"
SNAPSHOT="$(getvar snapshot-update-status)"
[[ -n "$BL" && -n "$RADIO" ]] || fail "Cannot identify firmware."
printf "Bootloader: %s\nBaseband: %s\nCurrent slot: %s\nSnapshot status: %s\n" "$BL" "$RADIO" "$SLOT" "$SNAPSHOT"
if [[ "$MODE" == --check ]]; then
  echo "Read-only checks complete. No flash or wipe performed. This does not certify compatibility."
  exit 0
fi
[[ "$SLOT" == b ]] || fail "V8 currently supports only the original slot-B layout; do not switch slots blindly."
[[ "$SNAPSHOT" == none ]] || fail "Finish pending OTA/snapshot operations first."
# Format: archive_manifest_sha256<TAB>bootloader<TAB>baseband<TAB>slot
# Each row must be validated on a real frankel with a known matching firmware baseline.
[[ -f "$HERE/validated-firmware.tsv" ]] || fail "No maintainer-validated firmware manifest; flashing is disabled."
awk -F "\t" -v a="$ARCHIVE_MANIFEST" -v b="$BL" -v r="$RADIO" '$1==a && $2==b && $3==r && $4=="b" {ok=1} END {exit !ok}' "$HERE/validated-firmware.tsv" || fail "This archive/firmware/slot combination has not been approved."
echo "=== Extract ROM into a new local directory ==="
WORK="$(mktemp -d "$ROOT/extracted.XXXXXX")"
printf "Extraction directory: %s\n" "$WORK"
(cd "$ROOT"; cat "${PARTS[@]}") | gzip -dc | tar --no-same-owner --no-same-permissions -xf - -C "$WORK"
ROM="$WORK/NothingOS-V8-Clean"
BOOT="$WORK/ubuntu-touch-frankel/native-port/frankel-backup-20261208-023641"
(cd "$ROM" && sha256sum -c SHA256SUMS)
(cd "$BOOT" && sha256sum -c SHA256SUMS)
LOGICAL=(system product system_ext vendor)
PHYSICAL=(boot init_boot dtbo vendor_kernel_boot vendor_boot vbmeta vbmeta_system)
bootimage() { if [[ "$1" == vendor_boot ]]; then printf "%s\n" "$ROM/images/vendor_boot.img"; else printf "%s\n" "$BOOT/${1}_b.img"; fi; }
for p in "${PHYSICAL[@]}"; do
  img="$(bootimage "$p")"; [[ -s "$img" ]] || fail "Missing $img"
  size="$(getvar "partition-size:${p}_b")"; [[ "$size" =~ ^(0[xX][0-9a-fA-F]+|[0-9]+)$ ]] || fail "Unknown size of ${p}_b"
  (( $(stat -c%s "$img") <= size )) || fail "Image too large for ${p}_b"
done
for p in "${LOGICAL[@]}"; do
  img="$ROM/images/$p.img"; [[ -s "$img" ]] || fail "Missing $img"
  python3 - "$img" <<'PY'
import os, sys
p=sys.argv[1]
with open(p, "rb") as f:
    if f.read(4)==bytes.fromhex("3aff26ed"): sys.exit("Sparse image unsupported by this installer.")
if os.path.getsize(p)%4096: sys.exit("Image is not block-aligned.")
PY
done
echo "WARNING: ALL PERSONAL DATA WILL BE ERASED. Back up files and ensure eSIM reactivation is available."
read -r -p "Type CLEAN INSTALL to continue: " consent
[[ "$consent" == "CLEAN INSTALL" ]] || fail "Cancelled."
wait_mode() { local want="$1"; for ((i=0;i<90;i++)); do if [[ "$(getvar is-userspace || true)" == "$want" ]]; then return; fi; sleep 2; done; fail "Device did not enter expected Fastboot mode."; }
"${FB[@]}" reboot fastboot
wait_mode yes
[[ "$(getvar product)" == frankel && "$(getvar current-slot)" == b && "$(getvar snapshot-update-status)" == none ]] || fail "Device state changed."
for p in "${LOGICAL[@]}"; do
  [[ "$(getvar "is-logical:${p}_b")" == yes ]] || fail "Missing logical partition ${p}_b"
  current="$(getvar "partition-size:${p}_b")"; [[ "$current" =~ ^(0[xX][0-9a-fA-F]+|[0-9]+)$ ]] || fail "Unknown size of ${p}_b"
done
# Shrink first; never delete another slot or snapshot to make room.
for p in "${LOGICAL[@]}"; do
  target="$(stat -c%s "$ROM/images/$p.img")"; current="$(getvar "partition-size:${p}_b")"
  if (( current > target )); then "${FB[@]}" resize-logical-partition "${p}_b" "$target"; fi
done
for p in "${LOGICAL[@]}"; do
  target="$(stat -c%s "$ROM/images/$p.img")"; current="$(getvar "partition-size:${p}_b")"
  if (( current != target )); then "${FB[@]}" resize-logical-partition "${p}_b" "$target"; fi
done
for p in "${LOGICAL[@]}"; do "${FB[@]}" flash "${p}_b" "$ROM/images/$p.img"; done
"${FB[@]}" reboot bootloader
wait_mode no
[[ "$(getvar product)" == frankel && "$(getvar current-slot)" == b && "$(getvar version-bootloader)" == "$BL" && "$(getvar version-baseband)" == "$RADIO" ]] || fail "Device state changed."
for p in "${PHYSICAL[@]}"; do "${FB[@]}" flash "${p}_b" "$(bootimage "$p")"; done
"${FB[@]}" -w
# No bootloader/radio/super metadata flash, slot switch, or relock.
echo "Flash and wipe commands completed. Boot is not yet verified."
echo "Reboot manually from Fastboot only after reviewing successful output."
