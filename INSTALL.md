# Install NOS5 V8.1 Beta 1

## 1. Check compatibility

This is an experimental private tester release. Full installation from another ROM is not yet hardware-tested. Do not proceed on an unsupported device or without an off-device backup and a known-compatible stock recovery option.

Supported test baseline: Pixel 10 (frankel), already unlocked, active slot B, bootloader `deepspace-17.4-16433848`, baseband `g5400i-260818-261007-B-16536938`, no pending snapshots. Do not downgrade firmware, switch slots just to meet these requirements, or relock the bootloader. Firmware matching alone does not guarantee rollback compatibility.

## 2. Get the installer

Open [V8.1 Beta 1](https://github.com/cashhwocky/NothingOS-frankel/releases/tag/v8.1-beta1). Download only `nothingos-installer_0.5.0_all.deb`. If the release is unavailable, ask the maintainer for access; do not use the older backup installer.

On Ubuntu, install the package from your Downloads directory:

```bash
cd ~/Downloads
sudo apt install ./nothingos-installer_0.5.0_all.deb
```

Install current [official Android Platform-Tools](https://developer.android.com/tools/releases/platform-tools) and ensure fastboot is on PATH. Authenticate GitHub CLI with `gh auth login` using your own authorized account. Allow sufficient free storage for downloaded and extracted images (at least 25 GB recommended).

## 3. Installation

Open Nothing OS Installer from the Ubuntu applications menu. Connect the phone in bootloader Fastboot mode (Power + Volume Down on a powered-off phone). Choose Install NOS5. The app downloads and checks the ROM and exact beta patch, verifies the device baseline, then requests explicit wipe consent. If the app refuses to continue, do not bypass its checks. The installer will not delete the other slot to make space.

All personal data will be erased. A failed partial installation can require recovery. Keep the USB connection stable. The complete fresh-install path remains experimental.

## 4. After setup

AT&T eSIM detection without manual DSDS activation was confirmed on the maintainer's existing V8 installation after a factory reset. Test calls, SMS, mobile data and reboot stability; report any issues privately. Do not erase the eSIM to troubleshoot. Quick Share is unverified.
