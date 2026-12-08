# Nothing OS V8 — Ubuntu installer (experimental)

**Status: archive backup, not a validated general-purpose ROM release.** Do not advertise as compatible with every Pixel 10. This installer is deliberately gated until the maintainer has validated the archived images, source firmware and a clean install on physical hardware.

## Requirements

- Ubuntu Linux, current official Google Android SDK Platform-Tools (`fastboot` on PATH), Python 3, GNU coreutils, tar and gzip.
- Pixel 10 (`frankel`), already unlocked, started in bootloader Fastboot mode, one device connected. The original V8 layout is slot B only; never switch slots merely to satisfy this requirement.
- All three archive parts, SHA256SUMS and NothingOS-V8-frankel-supplement.tar.gz from the same private GitHub prerelease, sufficient local storage for the extracted raw images, an off-device backup and access to carrier eSIM reactivation.

## Read-only preflight

Download `install-ubuntu.sh` from this repository and the three archive parts, SHA256SUMS and NothingOS-V8-frankel-supplement.tar.gz from the same release. Keep the script next to this document and run:

```bash
bash install-ubuntu.sh --check /path/to/archive-directory
```

This checks the pinned archive manifest, all three archive hashes, four supplementary image hashes, device model, unlock state and firmware identifiers without writing device partitions. A successful preflight does not establish flash compatibility.

## Flashing is not enabled in this draft

The `--flash` path requires a maintainer-provided `validated-firmware.tsv` beside the script, with a matching archive manifest SHA256, bootloader version, baseband version and slot B. No validated entries are currently shipped. Do not create an entry solely because the device passes the preflight. Before enabling a release, establish the actual source image provenance and rollback compatibility, verify all boot and vendor images and their AVB configuration, confirm dynamic-partition capacity and snapshot state, and test the recovery plan and clean installation on a physical device. Review the script and test it with mocked Fastboot first. Matching firmware identifiers alone do not establish every slot's rollback state.

The draft includes six logical images (system, product, system_ext, vendor, system_dlkm and vendor_dlkm) and eight boot/metadata images, including vbmeta_vendor. pvmfw is backup-only and is never flashed; verify the installed pvmfw baseline independently. The draft will require the exact CLEAN INSTALL phrase before any partition writes. It never flashes bootloader or radio firmware, raw super metadata, deletes alternate-slot partitions, switches slots, unlocks or relocks the bootloader. It stops on a failed command; a partial flash may still need recovery. Do not reboot blindly after failure. No dirty-flash path is provided. Nothing OS telephony and eSIM behavior must be tested before labeling this a daily-driver release.

Keep the existing backup private until proprietary redistribution permissions and contents are reviewed. Do not add device-specific personal data or signing keys to releases.
