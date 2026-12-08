# Nothing OS V8 for Pixel 10

An experimental Android 17 Nothing OS port for Google Pixel 10 (`frankel`). The archived images and supplementary kernel modules have passed integrity checks; a general-purpose clean flash has not yet been validated. **Private prerelease; do not redistribute proprietary images without permission.**

## Ubuntu quick start — verification only

Install current official [Android SDK Platform-Tools](https://developer.android.com/tools/releases/platform-tools) and the authenticated GitHub CLI (`gh`). Ensure Fastboot is on PATH, back up your phone and enter bootloader Fastboot using Power + Volume Down. An already unlocked `frankel` is required. No unlocking or relocking is performed.

```bash
mkdir -p ~/nothingos-v8-release && cd ~/nothingos-v8-release
gh release download v8-backup-20261208-090930 --repo cashhwocky/NothingOS-frankel --pattern 'NothingOS-V8-frankel.tar.gz.part*' --pattern SHA256SUMS --pattern NothingOS-V8-frankel-supplement.tar.gz --skip-existing
gh api repos/cashhwocky/NothingOS-frankel/contents/install-ubuntu.sh --jq .content | base64 -d > install-ubuntu.sh
bash -n install-ubuntu.sh
bash install-ubuntu.sh --check "$PWD"
```

The installer reads firmware identifiers and verifies the release images without writing partitions. It recognizes both Fastboot device listing formats; start in bootloader mode rather than fastbootd. If preflight passes, that does **not** mean flashing is approved.

## Compatibility and clean-install status

- Pixel 10 (`frankel`) only. The original layout is slot B; no automatic slot switching or deletion of another slot.
- Observed baseline: bootloader `deepspace-17.4-16433848`, baseband `g5400i-260818-261007-B-16536938`. These are observations, not a compatibility allowlist.
- Flash mode stays disabled pending verified firmware provenance, rollback compatibility, partition capacity and real-device testing. Every supported future installation will require a complete data wipe and explicit confirmation.
- No firmware downgrade, bootloader relock, or automatic deletion of other-slot partitions. The installer rejects insufficient aggregate super capacity; this check cannot guarantee allocation success.
- Telephony, eSIM, mobile data, Wi-Fi and reboot stability still require qualification.

[Private V8 archive release](https://github.com/cashhwocky/NothingOS-frankel/releases/tag/v8-backup-20261208-090930) · [Detailed installation notes](INSTALL.md)

Use the current installer from the default branch, rather than the older installer attached to the archived release. Keep a known-compatible official recovery path available.

## Cellular fix: DSDS

On the maintainer's Pixel 10, a clean installation left AT&T on eUICC port 1 while Android was in single-SIM mode. Enabling DSDS in Phone Information restored `NOT_READY,LOADED` and the 5G indicator. After setup and authorized USB debugging, run `adb shell am start -n com.android.phone/.settings.RadioInfo` and enable DSDS if it is off. Confirm with `adb shell 'cmd telecom get-sim-config; getprop gsm.sim.state'`. Do not erase your eSIM. Voice and mobile data still need verification.

`build-dsds-candidate.sh` is an offline candidate builder for a clean-install default of `persist.radio.multisim.config=dsds`. It preserves the original archive and produces a separate image. It is not hardware validated, does not regenerate AVB metadata and does not flash anything. The framework may also need to configure the modem through its multi-SIM service, so a property default alone is not guaranteed. No patched image has been released yet.
