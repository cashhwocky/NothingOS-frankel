#!/usr/bin/env bash
# Limited maintainer reinstall: only from an already booted matching V8 port.
# Never writes boot, vbmeta, bootloader, radio, pvmfw, DLKM or partition metadata.
set -Eeuo pipefail
trap 'echo "STOP at line $LINENO: $BASH_COMMAND. If partition writes began, do not reboot blindly." >&2' ERR
fail(){ echo "STOP: $*" >&2; exit 1; }
[[ $# == 1 ]] || fail "Usage: bash reinstall-v8.sh ARCHIVE_DIRECTORY"
ROOT="$(cd "$1" && pwd)"
for c in sha256sum tar gzip python3 timeout debugfs stat awk; do command -v "$c" >/dev/null || fail "Missing $c"; done
A="$(type -P adb || true)"; F="$(type -P fastboot || true)"
[[ -x "$A" && -x "$F" ]] || fail "Install current Android Platform-Tools and put adb and fastboot on PATH."
mapfile -t serials < <("$A" devices | awk '$2=="device" {print $1}')
[[ ${#serials[@]} == 1 ]] || fail "Start the existing Nothing OS on your Pixel 10, turn on USB debugging and authorize this computer. Fresh installations are not supported in this preview."
AD=("$A" -s "${serials[0]}"); FB=("$F" -s "${serials[0]}")
prop(){ timeout 15 "${AD[@]}" shell getprop "$1" | tr -d "\r"; }
[[ "$(prop ro.product.vendor.device)" == frankel || "$(prop ro.product.device)" == frankel ]] || fail "Not frankel."
[[ "$(prop sys.boot_completed)" == 1 && "$(prop ro.boot.slot_suffix)" == _b && "$(prop ro.boot.flash.locked)" == 0 ]] || fail "Matching booted slot B and unlocked bootloader required."
[[ "$(prop ro.build.version.release)" == 17 && "$(prop ro.bootloader)" == deepspace-17.4-16433848 ]] || fail "Android/bootloader baseline differs."
[[ "$(prop gsm.version.baseband)" == g5400i-260818-261007-B-16536938 || "$(prop gsm.version.baseband)" == g5400i-260818-261007-B-16536938,g5400i-260818-261007-B-16536938 ]] || fail "Radio baseline differs."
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
WORK="$(mktemp -d "$ROOT/reinstall.XXXXXX")"
echo "Extracting four original ROM images into $WORK"
(cd "$ROOT"; cat "${PARTS[@]}") | gzip -dc | tar --no-same-owner --no-same-permissions -xf - -C "$WORK" NothingOS-V8-Clean
ROM="$WORK/NothingOS-V8-Clean"
(cd "$ROM" && sha256sum -c SHA256SUMS)
LOGICAL=(system product system_ext vendor)
echo "=== Compare currently running OS with archived images ==="
for p in "${LOGICAL[@]}"; do
  key="ro.$p.build.fingerprint"; live="$(prop "$key")"
  [[ -n "$live" ]] || fail "Cannot identify currently running $p build."
  image="$ROM/images/$p.img"
  match=0
  for path in /build.prop /etc/build.prop /system/build.prop /system/etc/build.prop; do
    archived="$(debugfs -R "cat $path" "$image" 2>/dev/null | awk -v k="$key=" 'index($0,k)==1{print substr($0,length(k)+1)}' | tr -d "\r")"
    if [[ "$archived" == "$live" ]]; then match=1; break; fi
  done
  [[ "$match" == 1 ]] || fail "Existing $p fingerprint does not match the archived ROM. Fresh installs are not supported."
  echo "$p: existing build matches archive"
done
echo "This is a clean reinstall of the original V8, not the untested DSDS-default image."
echo "All personal data will be erased. DSDS may need manual activation after setup."
read -r -p "Type CLEAN INSTALL to continue: " consent
[[ "$consent" == "CLEAN INSTALL" ]] || fail "Cancelled."
gv(){ local out; out="$(timeout 10 "${FB[@]}" getvar "$1" 2>&1)" || return 1; printf "%s\n" "$out" | tr -d "\r" | sed -E 's/^\(bootloader\)[[:space:]]*//' | awk -v key="$1: " 'index($0,key)==1 {print substr($0,length(key)+1); exit}'; }
wait_mode(){ local mode="$1"; for ((i=0;i<30;i++)); do if [[ "$(gv is-userspace || true)" == "$mode" ]]; then return 0; fi; sleep 2; done; fail "Phone did not enter the expected mode.";}
check_bootloader(){ [[ "$(gv product)" == frankel && "$(gv unlocked)" == yes && "$(gv current-slot)" == b && "$(gv version-bootloader)" == deepspace-17.4-16433848 && "$(gv version-baseband)" == g5400i-260818-261007-B-16536938 && "$(gv snapshot-update-status)" == none ]] || fail "Bootloader firmware or slot state differs from the known baseline."; }
"${AD[@]}" reboot bootloader
wait_mode no
check_bootloader
"${FB[@]}" reboot fastboot
wait_mode yes
[[ "$(gv product)" == frankel && "$(gv current-slot)" == b && "$(gv snapshot-update-status)" == none ]] || fail "Fastbootd state differs."
echo "=== Verify exact partition layout (no resizing permitted) ==="
for p in "${LOGICAL[@]}" system_dlkm vendor_dlkm; do
  [[ "$(gv "is-logical:${p}_b")" == yes ]] || fail "Missing logical partition $p."
  size="$(gv "partition-size:${p}_b")"; [[ "$size" =~ ^(0[xX][0-9a-fA-F]+|[0-9]+)$ ]] || fail "Unknown partition size."
  if [[ "$p" == system_dlkm ]]; then target=11202560; elif [[ "$p" == vendor_dlkm ]]; then target=39047168; else target="$(stat -c%s "$ROM/images/$p.img")"; fi
  (( size == target )) || fail "Partition size differs: $p. No resizing or flashing done."
  echo "$p: exact size match"
done
echo "=== Reinstalling matching archived OS partitions ==="
for p in "${LOGICAL[@]}"; do
  "${FB[@]}" flash "${p}_b" "$ROM/images/$p.img"
done
"${FB[@]}" reboot bootloader
wait_mode no
check_bootloader
echo "=== Clean factory reset ==="
"${FB[@]}" -w
"${FB[@]}" reboot
echo "Reinstall commands completed. Complete setup; enable DSDS if cellular is missing. Boot and calls/data not yet verified."
