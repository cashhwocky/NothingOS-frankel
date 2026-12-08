#!/usr/bin/env bash
# One-command download, verification and gated clean installation for frankel.
set -Eeuo pipefail
trap 'echo "STOP at line $LINENO: $BASH_COMMAND" >&2' ERR
fail(){ echo "STOP: $*" >&2; exit 1; }
MODE="${1:---check}"
case "$MODE" in --check|--flash|--postboot|--candidate|--reinstall) ;; *) fail "Usage: bash auto-flash.sh [--check|--flash|--postboot|--candidate|--reinstall] [download-directory]";; esac
[[ $# -le 2 ]] || fail "Too many arguments."
REPO=cashhwocky/NothingOS-frankel
TAG=v8-backup-20261208-090930
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ "$MODE" == --postboot ]]; then
  A="$(type -P adb || true)"; [[ -x "$A" ]] || fail "Install official Android Platform-Tools."
  mapfile -t serials < <("$A" devices | awk '$2=="device" {print $1}')
  [[ ${#serials[@]} == 1 ]] || fail "Connect one phone and authorize USB debugging on its screen."
  AD=("$A" -s "${serials[0]}")
  prop(){ "${AD[@]}" shell getprop "$1" | tr -d "\r"; }
  [[ "$(prop ro.product.device)" == frankel || "$(prop ro.product.vendor.device)" == frankel ]] || fail "Not frankel."
  [[ "$(prop sys.boot_completed)" == 1 ]] || fail "Complete first boot and setup first."
  cfg="$("${AD[@]}" shell cmd telecom get-sim-config | tr -d "\r")"
  if [[ "$cfg" != dsds ]]; then
    echo "Opening Phone Information. Enable DSDS on your phone; allow any requested restart."
    "${AD[@]}" shell am start -n com.android.phone/.settings.RadioInfo
    echo "After the switch and any reboot, rerun --postboot."
    exit 3
  fi
  sim="$(prop gsm.sim.state)"
  echo "DSDS: $cfg; SIM state: $sim"
  case ",$sim," in *,LOADED,*) echo "SIM application loaded. Test a normal call, SMS, and mobile data with Wi-Fi off."; ;; *) fail "No loaded SIM application. Do not erase or disable the eSIM.";; esac
  exit 0
fi
for tool in gh sha256sum tar gzip python3; do command -v "$tool" >/dev/null || fail "Missing $tool"; done
ROOT="${2:-$HOME/nothingos-v8-release}"; mkdir -p "$ROOT"; ROOT="$(cd "$ROOT" && pwd)"
[[ -f "$HERE/install-ubuntu.sh" && -f "$HERE/build-dsds-candidate.sh" ]] || fail "Clone the repository; companion scripts must be present."
missing=0
for f in NothingOS-V8-frankel.tar.gz.part000 NothingOS-V8-frankel.tar.gz.part001 NothingOS-V8-frankel.tar.gz.part002 SHA256SUMS NothingOS-V8-frankel-supplement.tar.gz; do
  [[ -f "$ROOT/$f" ]] || missing=1
done
if (( missing )); then
  gh auth status >/dev/null 2>&1 || fail "Authenticate with gh auth login using an account with repository access."
  echo "Downloading pinned private prerelease (existing files are retained)..."
  gh release download "$TAG" --repo "$REPO" --dir "$ROOT" --pattern "NothingOS-V8-frankel.tar.gz.part*" --pattern SHA256SUMS --pattern NothingOS-V8-frankel-supplement.tar.gz --skip-existing
fi
if [[ "$MODE" == --reinstall ]]; then
  fail "The reinstall-only preview is retired. Use the normal Fastboot installation workflow after qualification."
fi
if [[ "$MODE" == --check || "$MODE" == --flash ]]; then
  [[ -f "$HERE/beta-firmware.tsv" ]] || fail "Missing published beta manifest. Use the beta release package."
  if [[ ! -f "$ROOT/product-dsds.blocks.gz" ]]; then
    gh auth status >/dev/null 2>&1 || fail "Authenticate with gh auth login using an account with repository access."
    gh release download v8.1-beta1 --repo "$REPO" --dir "$ROOT" --pattern product-dsds.blocks.gz --skip-existing
  fi
fi
if [[ "$MODE" == --candidate ]]; then
  cd "$ROOT"
  printf "%s  SHA256SUMS\n" 7efe249137d741db07cc30ce9916cc151fe71e43ecb0bef3b36e1b1be03133f8 | sha256sum -c -
  sha256sum -c SHA256SUMS
  WORK="$(mktemp -d "$ROOT/candidate-source.XXXXXX")"
  cat NothingOS-V8-frankel.tar.gz.part000 NothingOS-V8-frankel.tar.gz.part001 NothingOS-V8-frankel.tar.gz.part002 | gzip -dc | tar --no-same-owner --no-same-permissions -xf - -C "$WORK" NothingOS-V8-Clean
  bash "$HERE/build-dsds-candidate.sh" "$WORK/NothingOS-V8-Clean" "$WORK/output"
  echo "Candidate is local only. Do not distribute or flash before qualification."
  exit 0
fi
bash -n "$HERE/install-ubuntu.sh"
bash "$HERE/install-ubuntu.sh" "$MODE" "$ROOT"
if [[ "$MODE" == --flash ]]; then
  echo "After successful reboot and authorized USB debugging, run bash auto-flash.sh --postboot."
fi
