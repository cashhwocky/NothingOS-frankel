# Nothing OS 5 for Pixel 10

**V8.1 Beta 1 • Android 17 • Pixel 10 (frankel)**

An experimental Nothing OS port with automatic eSIM detection.

## Start here

[**Download the Ubuntu installer — V8.1 Beta 1**](https://github.com/cashhwocky/NothingOS-frankel/releases/tag/v8.1-beta1)

The download becomes available once the maintainer publishes the private beta. If the link is unavailable, the beta has not been published or your account does not have access. Do not download older installer builds from the backup release.

You only need the `nothingos-installer_0.5.0_all.deb` file. The installer handles the ROM archive and cellular patch downloads.

## Before you install

This is a limited experimental beta, not a universal or daily-driver release. The previous ROM does not need to be Nothing OS, but the complete fresh-install workflow has not yet been hardware-tested.

- Pixel 10 (`frankel`) with an already unlocked bootloader.
- Slot B, bootloader `deepspace-17.4-16433848`, baseband `g5400i-260818-261007-B-16536938`, no pending snapshots.
- Ubuntu, current official Android Platform-Tools and authenticated GitHub CLI with access to this private repository.
- Back up personal data and have a compatible stock recovery option and eSIM reactivation access. Installation wipes personal data.

Do not change slots or downgrade firmware to meet these requirements. Matching firmware identifiers alone do not guarantee rollback or partition-layout compatibility.

[Read the installation guide](INSTALL.md)

## What's working?

The maintainer confirmed that the exact patched product image boots and automatically detects AT&T eSIM after a factory reset, without manually enabling DSDS.

Calls, SMS, mobile-data stability, IMS, eSIM toggling, Quick Share, and installation from another ROM remain unverified.

## Maintainers

[Release publishing instructions](MAINTAINER.md). The original V8 backup is retained separately and is not the user download. Keep proprietary images private unless redistribution permission has been obtained.
