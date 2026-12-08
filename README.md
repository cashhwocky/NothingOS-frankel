# Nothing OS V8 for Pixel 10

An experimental Android 17 Nothing OS port for Google Pixel 10 (`frankel`). The archived images and supplementary kernel modules have passed integrity checks; a general-purpose clean flash has not yet been validated. **Private prerelease; do not redistribute proprietary images without permission.**

## Ubuntu desktop app

Download the newest `.deb` from the [private prerelease](https://github.com/cashhwocky/NothingOS-frankel/releases/tag/v8-backup-20261208-090930), install it, and open **NOS5 Installer** (listed as Nothing OS Installer in the app menu). Version 0.2.0 simplifies the interface to one **Install NOS5** button, automatic reuse of downloaded archives, and technical details in the Help menu. The label NOS5 is the requested UI branding, not a newly verified ROM version.

This is a developer preview. The install action clearly reports that installation is not available until the firmware qualification manifest exists, without downloading or writing anything. A future qualified build will automatically verify and then ask for explicit wipe consent. The DSDS helper is in Help > Cellular setup (after boot). The ROM's automatic DSDS default and general-purpose flashing are still unverified. No hardware or GUI runtime testing of version 0.2.0 has been completed.

## Ubuntu quick start

Install current official [Android SDK Platform-Tools](https://developer.android.com/tools/releases/platform-tools), Git, and the GitHub CLI. Sign in using `gh auth login` with an account that can access this private repository. Ensure Fastboot is on PATH. Back up the phone and enter bootloader Fastboot (Power + Volume Down). An already unlocked frankel is required.

```bash
gh repo clone cashhwocky/NothingOS-frankel
cd NothingOS-frankel
bash auto-flash.sh --check
```

The launcher downloads all pinned release assets, reuses existing files and verifies their integrity and device identity. To use an existing archive directory, pass it as a second argument.

The intended clean-install command is `bash auto-flash.sh --flash`. It calls the guarded installer, which currently refuses to flash because there is no qualified firmware manifest. Do not bypass that gate. A clean install will require explicit data-wipe consent. Nothing will unlock or relock your bootloader.

After first boot, complete setup and authorize USB debugging on the phone, then use `bash auto-flash.sh --postboot`. This checks DSDS and the SIM application state, opens the native DSDS settings if necessary, and asks you to test actual cellular service. It does not silently authorize ADB, toggle your eSIM, or force modem settings.

For maintainers, `bash auto-flash.sh --candidate` downloads and verifies the original archive and prepares a separate local DSDS-default product image without writing the phone. It needs free disk space, e2fsprogs and local sudo for the image mount. This candidate remains unqualified and must not be automatically flashed.

## Compatibility and clean-install status

- Pixel 10 (`frankel`) only. The original layout is slot B; no automatic slot switching or deletion of another slot.
- Observed baseline: bootloader `deepspace-17.4-16433848`, baseband `g5400i-260818-261007-B-16536938`. These are observations, not a compatibility allowlist.
- Flash mode stays disabled pending verified firmware provenance, rollback compatibility, partition capacity and real-device testing. Every supported future installation will require a complete data wipe and explicit confirmation.
- No firmware downgrade, bootloader relock, or automatic deletion of other-slot partitions. The installer rejects insufficient aggregate super capacity; this check cannot guarantee allocation success.
- One device booted V8 after a device-specific clean restore, but DSDS had to be enabled manually before the AT&T eSIM loaded. Voice calls, SMS, mobile data, Wi-Fi, eSIM toggling and reboot stability still require qualification. Other firmware and slot layouts are unsupported.

[Private V8 archive release](https://github.com/cashhwocky/NothingOS-frankel/releases/tag/v8-backup-20261208-090930) · [Detailed installation notes](INSTALL.md)

Use the current installer from the default branch, rather than the older installer attached to the archived release. Keep a known-compatible official recovery path available.

## Cellular fix: DSDS

On the maintainer's Pixel 10, a clean installation left AT&T on eUICC port 1 while Android was in single-SIM mode. Enabling DSDS in Phone Information restored `NOT_READY,LOADED` and the 5G indicator. After setup and authorized USB debugging, run `adb shell am start -n com.android.phone/.settings.RadioInfo` and enable DSDS if it is off. Confirm with `adb shell 'cmd telecom get-sim-config; getprop gsm.sim.state'`. Do not erase your eSIM. Voice and mobile data still need verification.

`build-dsds-candidate.sh` is an offline candidate builder for a clean-install default of `persist.radio.multisim.config=dsds`. It preserves the original archive and produces a separate image. It is not hardware validated, does not regenerate AVB metadata and does not flash anything. The framework may also need to configure the modem through its multi-SIM service, so a property default alone is not guaranteed. No patched image has been released yet.
