#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")"
outdir=dist
if (( $# )); then outdir="$1"; fi
mkdir -p "$outdir"; out="$(cd "$outdir" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
pkg="$work/pkg"
install -d "$pkg/DEBIAN" "$pkg/usr/lib/nothingos-installer" "$pkg/usr/bin" "$pkg/usr/share/applications"
for f in installer-gui.py auto-flash.sh install-ubuntu.sh build-dsds-candidate.sh reinstall-v8.sh; do
  install -m 0644 "$f" "$pkg/usr/lib/nothingos-installer/$f"
done
if [[ -f validated-firmware.tsv ]]; then install -m 0644 validated-firmware.tsv "$pkg/usr/lib/nothingos-installer/"; fi
cat > "$pkg/DEBIAN/control" <<'EOF'
Package: nothingos-frankel-installer
Version: 0.3.0
Architecture: all
Maintainer: NothingOS frankel project
Depends: python3, python3-tk, bash, gh, coreutils, tar, gzip, grep, sed, e2fsprogs
Conflicts: nothingos-installer
Replaces: nothingos-installer
Section: utils
Priority: optional
Description: Experimental Nothing OS V8 installer for Pixel 10
 Single-action NOS5 desktop installer preview with guided cellular setup.
 Limited matching-V8 reinstall; fresh installs remain gated.
 Official Android SDK Platform-Tools must be installed separately.
EOF
cat > "$pkg/usr/bin/nothingos-installer" <<'EOF'
#!/bin/sh
exec python3 /usr/lib/nothingos-installer/installer-gui.py "$@"
EOF
chmod 0755 "$pkg/usr/bin/nothingos-installer"
cat > "$pkg/usr/share/applications/nothingos-installer.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Nothing OS Installer
Comment=Experimental Pixel 10 ROM installer
Exec=nothingos-installer
Icon=phone
Terminal=false
Categories=Utility;
EOF
python3 - "$pkg/usr/lib/nothingos-installer/installer-gui.py" <<'PY'
import ast, pathlib, sys
ast.parse(pathlib.Path(sys.argv[1]).read_text())
PY
for f in auto-flash.sh install-ubuntu.sh build-dsds-candidate.sh reinstall-v8.sh; do bash -n "$f"; done
dpkg-deb --root-owner-group --build "$pkg" "$out/nothingos-installer_0.3.0_all.deb"
