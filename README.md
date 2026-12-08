# Nothing OS V8 for Pixel 10

An experimental Android 17 Nothing OS port for Google Pixel 10 (`frankel`). The archived images and supplementary kernel modules have passed integrity checks; a general-purpose clean flash has not yet been validated. **Private prerelease; do not redistribute proprietary images without permission.**

## Ubuntu desktop app

The development version 0.4.0 restores the intended fresh-ROM Fastboot workflow: connect an unlocked frankel in bootloader mode, click Install NOS5, and confirm a clean wipe only after verification. It does not require an existing Nothing OS installation or USB debugging in the previous ROM. The observed Android 17 bootloader/baseband and slot-B layout are currently required. Other configurations are unqualified.

The cellular-fixed product image is being developed separately via the Build NOS5 cellular-fix candidate Actions workflow. A verified binary delta and resulting image hash will be required in the qualification manifest before the installer is allowed to write any partitions. The candidate build is not hardware validated. Until qualification, the development app can check compatibility but cannot flash. Older release packages are experimental and should not be used for general installations. Development CI no longer automatically publishes intermediate packages.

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
- Flash mode stays disabled pending verified firmware provenance, rollback compatibility, partition capacity and real-device testing of the DSDS-fixed image. Every supported future installation will require a complete data wipe and explicit confirmation.
- No firmware downgrade, bootloader relock, or automatic deletion of other-slot partitions. The installer rejects insufficient aggregate super capacity; this check cannot guarantee allocation success.
- One device booted V8 after a device-specific clean restore, but DSDS had to be enabled manually before the AT&T eSIM loaded. Voice calls, SMS, mobile data, Wi-Fi, eSIM toggling and reboot stability still require qualification. Other firmware and slot layouts are unsupported.

[Private V8 archive release](https://github.com/cashhwocky/NothingOS-frankel/releases/tag/v8-backup-20261208-090930) · [Detailed installation notes](INSTALL.md)

Use the current installer from the default branch, rather than the older installer attached to the archived release. Keep a known-compatible official recovery path available.

## Cellular fix: DSDS

On the maintainer's Pixel 10, a clean installation left AT&T on eUICC port 1 while Android was in single-SIM mode. Enabling DSDS in Phone Information restored `NOT_READY,LOADED` and the 5G indicator. After setup and authorized USB debugging, run `adb shell am start -n com.android.phone/.settings.RadioInfo` and enable DSDS if it is off. Confirm with `adb shell 'cmd telecom get-sim-config; getprop gsm.sim.state'`. Do not erase your eSIM. Voice and mobile data still need verification.

`build-dsds-candidate.sh` is an offline candidate builder for a clean-install default of `persist.radio.multisim.config=dsds`. It preserves the original archive and produces a separate image. It is not hardware validated, does not regenerate AVB metadata and does not flash anything. The framework may also need to configure the modem through its multi-SIM service, so a property default alone is not guaranteed. The DSDS candidate workflow builds a compact xdelta artifact and verifies reconstruction. No qualified patched image has been released yet.
