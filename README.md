# NOS5 V8.1 for Pixel 10

Experimental Nothing OS port on Android 17 for Pixel 10 (`frankel`). Private tester builds only; do not redistribute proprietary images without permission.

## V8.1 beta 1

The maintainer reported successful boot and automatic AT&T eSIM detection after flashing the locally patched product image and performing a factory reset. The patch sets `persist.radio.multisim.config=dsds`. Calls, data stability, IMS, eSIM toggling and Quick Share remain unverified. The entire fresh-install desktop workflow has not yet been hardware-tested.

The private beta release is prepared by `publish-beta.sh` on the maintainer's PC. It verifies the original image and exact tested product image, builds a small block delta, reconstructs and compares it byte-for-byte, pins both hashes into the Ubuntu .deb and creates the private prerelease. No image is rebuilt from scratch for this release.

When published: [V8.1 beta 1](https://github.com/cashhwocky/NothingOS-frankel/releases/tag/v8.1-beta1).

## Installer scope

The beta .deb has one Install NOS5 action. It downloads the pinned original archive and beta patch from the private repository, verifies their integrity, checks the Fastboot device and asks for explicit clean-install consent. It does not require the previous ROM to be Nothing OS. Install current official Android Platform-Tools on PATH and authenticate GitHub CLI with repository access. Development builds without the beta manifest cannot flash.

Only an already unlocked frankel on the observed slot-B bootloader `deepspace-17.4-16433848` and baseband `g5400i-260818-261007-B-16536938` baseline, with no pending snapshots, is accepted. Matching firmware identifiers do not guarantee rollback, installed pvmfw or partition-layout compatibility. Fresh installation from another ROM is experimental and must be tested before broad distribution. The installer does not delete the alternate slot to free space, downgrade bootloader/radio firmware, unlock, relock or switch slots. Inadequate super space can prevent installation. Clean installation erases all personal data; ensure off-device backup, compatible recovery and eSIM reactivation access.

The original archive is retained at [V8 backup](https://github.com/cashhwocky/NothingOS-frankel/releases/tag/v8-backup-20261208-090930). Older installer packages are obsolete. 
