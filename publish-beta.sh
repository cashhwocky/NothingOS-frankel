#!/usr/bin/env bash
# Publish only the exact product image tested on the maintainer's own device.
set -Eeuo pipefail
fail(){ echo "STOP: $*" >&2; exit 1; }
[[ $# == 2 ]] || fail "Usage: bash publish-beta.sh ORIGINAL_V8_DIRECTORY TESTED_PRODUCT_IMAGE"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE="$(realpath "$1")"
IMAGE="$(realpath "$2")"
REPO=cashhwocky/NothingOS-frankel
TAG=v8.1-beta1
for tool in gh git python3 sha256sum dpkg-deb debugfs e2fsck; do command -v "$tool" >/dev/null || fail "Missing $tool"; done
[[ "$(gh repo view "$REPO" --json visibility --jq .visibility)" == PRIVATE ]] || fail "Keep the proprietary archive private."
if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then fail "Beta release already exists; refusing to replace it."; fi
[[ -f "$BASE/images/product.img" && -f "$IMAGE" && -f "$(dirname "$IMAGE")/product-dsds-test.sha256" ]] || fail "Missing local tested image, original base or test checksum."
[[ "$(basename "$IMAGE")" == product-dsds-test.img ]] || fail "Unexpected tested image name."
(cd "$BASE" && sha256sum -c SHA256SUMS)
(cd "$(dirname "$IMAGE")" && sha256sum -c product-dsds-test.sha256)
[[ "$(stat -c%s "$IMAGE")" == 3985092608 ]] || fail "Unexpected product size."
debugfs -R 'cat /etc/build.prop' "$IMAGE" 2>/dev/null | grep -qx 'persist.radio.multisim.config=dsds' || fail "Missing DSDS default."
e2fsck -fn "$IMAGE"
WORK="$(mktemp -d "$HOME/NOS5-beta1.XXXXXX")"
echo "Release staging directory: $WORK"
python3 "$HERE/rom-block-delta.py" build "$BASE/images/product.img" "$IMAGE" "$WORK/product-dsds.blocks.gz"
python3 "$HERE/rom-block-delta.py" apply "$BASE/images/product.img" "$WORK/product-dsds.blocks.gz" "$WORK/reconstructed.img"
cmp "$WORK/reconstructed.img" "$IMAGE"
rm "$WORK/reconstructed.img"
DELTA_HASH="$(sha256sum "$WORK/product-dsds.blocks.gz" | cut -d' ' -f1)"
IMAGE_HASH="$(sha256sum "$IMAGE" | cut -d' ' -f1)"
printf '%s\t%s\t%s\t%s\t%s\t%s\n' 7efe249137d741db07cc30ce9916cc151fe71e43ecb0bef3b36e1b1be03133f8 deepspace-17.4-16433848 g5400i-260818-261007-B-16536938 b "$DELTA_HASH" "$IMAGE_HASH" > "$WORK/beta-firmware.tsv"
mkdir "$WORK/source"
for f in build-desktop-deb.sh installer-gui.py auto-flash.sh install-ubuntu.sh build-dsds-candidate.sh rom-block-delta.py; do cp "$HERE/$f" "$WORK/source/"; done
cp "$WORK/beta-firmware.tsv" "$WORK/source/"
bash "$WORK/source/build-desktop-deb.sh" "$WORK"
DEB="$WORK/nothingos-installer_0.5.0_all.deb"
test -s "$DEB"
dpkg-deb -c "$DEB" | grep -E 'beta-firmware.tsv|rom-block-delta.py'
(cd "$WORK" && sha256sum product-dsds.blocks.gz beta-firmware.tsv nothingos-installer_0.5.0_all.deb > BETA-SHA256SUMS)
cat > "$WORK/RELEASE.md" <<'EOF'
# Nothing OS V8.1 — NOS5 experimental beta 1

Android 17 port for Pixel 10 (frankel). Includes the exact locally tested DSDS product-image fix. The maintainer reported successful boot and automatic AT&T eSIM detection after a factory reset, without a manual DSDS switch.

**Experimental:** the full one-button fresh-install sequence from another ROM has not been tested. Calls, SMS, mobile data stability, IMS, eSIM toggling, Quick Share and other hardware functions are not yet fully validated. Not a daily-driver stability guarantee.

## Installation scope
- Pixel 10 frankel only, already unlocked, slot B, bootloader deepspace-17.4-16433848 and baseband g5400i-260818-261007-B-16536938.
- Matching firmware identifiers are necessary but do not guarantee rollback or partition-layout compatibility. Other firmware, slots and pending snapshots are unsupported.
- Ubuntu with current Google Android Platform-Tools on PATH and GitHub CLI authenticated for this private repo. The app downloads the original V8 archive plus the exact beta patch.
- Clean installation erases personal data. Back up off-device and have a compatible official recovery option and eSIM reactivation access.
- The installer will not delete the other slot to make space, flash radio/bootloader firmware, unlock or relock. A failed partial flash may require recovery.

This is a private tester prerelease. Do not redistribute proprietary ROM images without appropriate permissions.
EOF
COMMIT="$(git -C "$HERE" rev-parse HEAD)"
gh release create "$TAG" --repo "$REPO" --target "$COMMIT" --prerelease --title 'NOS5 V8.1 beta 1 — automatic eSIM detection' --notes-file "$WORK/RELEASE.md" "$WORK/product-dsds.blocks.gz" "$WORK/beta-firmware.tsv" "$WORK/BETA-SHA256SUMS" "$DEB"
echo "Release published privately: https://github.com/$REPO/releases/tag/$TAG"
echo "Staging retained: $WORK"
