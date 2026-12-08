# Publish V8.1 Beta 1 (maintainer only)

The exact hardware-tested product image lives on the maintainer's Ubuntu PC. Do not substitute the independently generated CI candidate. The GitHub archive must remain private pending redistribution permission.

Run this once from Ubuntu to package and publish the exact tested image:

```bash
D="$(mktemp -d "$HOME/NOS5-Release.XXXXXX")" && gh repo clone cashhwocky/NothingOS-frankel "$D" && bash "$D/publish-beta.sh" "$HOME/NothingOS-V8-Clean" "$HOME/NOS5-Patched.YNQPqK/product-dsds-test.img"
```

The script checks both images, creates a block delta, verifies byte-for-byte reconstruction, embeds the pinned manifest in the .deb and creates the private beta release. No phone changes occur. The original archive remains in the backup release.

Share only the [V8.1 Beta 1 release page](https://github.com/cashhwocky/NothingOS-frankel/releases/tag/v8.1-beta1) with authorized testers after the command completes successfully. They need only the .deb. The other assets are used automatically.

Before broad distribution, test the entire installation path on compatible hardware and verify cellular service and recovery. A successful product-image test does not qualify every device or source ROM.
