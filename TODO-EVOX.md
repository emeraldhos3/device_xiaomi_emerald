# EvoX cnb / emerald integration TODO

The goal is Evolution-X cnb (Android 17), with the standard EvoX platform and
standard shared LOS MTK projects. No local ROM build is authorized.

## Prepared

- [x] Confirm cnb Android 17 and official platform/product conventions.
- [x] Keep lineage_emerald product name and vendor/lineage path as required by EvoX.
- [x] Use EvoX GMS integration once; remove direct MindTheGapps inheritance.
- [x] Keep upstream Aperture with an auxiliary-camera-only overlay; omit its old app patches and launcher/OTA customization.
- [x] Select XiaomiDolby controls for the stock vendor DAP effect.
- [ ] Build and validate XiaomiDolby controls and effect persistence during playback; assess whether the old AudioFlinger suspension workaround is needed.
- [x] Add source manifest with private 308 vendor, kernel and official shared MTK projects.
- [x] Keep base Soong/hardware interface projects; do not import the old emerald forks.
- [x] Remove two checked overlay resources missing from EvoX target configs.
- [x] Update inherited product/SKU donor fingerprint versions to 308.

## Build server only

- [ ] Synchronize official EvoX cnb plus manifests/emerald-cnb.xml with private repo access.
- [ ] Run lunch/product evaluation and first evolution build on the server.
- [ ] Resolve actual module variants, install-rule collisions, policy and VINTF diagnostics.
- [ ] Check the rest of the overlays against the complete target resource sets.

## Deferred compatibility decisions

- [x] Add source CRYPTO_MUTEX lock compat for the two audited AEE consumers; retain daemons and validate on the next boot.
- [x] Select EvoX libaudioutils_shim and add it to both audited audio-core ELF dependencies; next-build audio validation remains open.
- [x] Keep 308 tinyxml2 under its own SONAME and redirect audited blob consumers; next-build CFI/runtime validation remains open.
- [ ] libmnl distinct MTK/netfilter APIs: choose path/SONAME handling after consumer audit.
- [ ] Wi-Fi library conflicts: evaluate proper preferred-prebuilt selection and source variants.
- [ ] Shared MTK health/InCallService/interfaces/thermal/config adaptations: deferred.
- [ ] Compare actual EvoX LightsService, AudioFlinger and libgui with inherited hook properties.
- [x] Move mi_display subsystem/permissions into device-owned vendor/odm/etc/ueventd.rc.
- [ ] Boot-test the new device-side ueventd configuration and fingerprint HBM.
- [ ] Revalidate stock 308 LVTS suspend/resume behavior; 305 binary replacement is not applied.
- [ ] Boot/hardware tests: display/brightness, camera, fingerprint, calls/IMS, audio, Wi-Fi,
      sensors, charging and thermal. Compilation alone does not close these items.

No new framework forks are planned. Use device configuration/compat modules where
appropriate; justify any minimal platform patches with actual failures. Custom
Aperture patches and Lineage UI customization are not port goals. Keep the
standard Aperture app selected by EvoX.

## Confirmed by the 12 December ADB/source audit

- [x] Open awinic HAL from 8b3f7c0 registers IVibrator/default. Stock vibrator
      executable, init rc files and VINTF fragment are excluded from extraction.
      A fresh source build still needs device verification.
- [x] 308 audio HAL mutex_get_enable_flag: EvoX libaudioutils_shim is selected and
      added as DT_NEEDED to ARM32/64 core implementations during extraction.
      See build/BOOT-FIXES.md; runtime audio validation remains open.
- [ ] Base EvoX AudioFlinger lacks the inherited simulate_device_connections property
      hook. The existing property is not evidence that the workaround is active.
- [ ] Base EvoX LightsService sends 8-bit RGB; the inherited 12-bit light-HAL setting
      requires a compatible implementation or an explicitly evaluated alternate path.
- [x] 308 AEE legacy C CRYPTO_MUTEX imports use libemerald_crypto_compat through
      explicit extraction fixups. libaedv is retained; no blanket daemon removal.
      The next source build still needs a device test.
- [ ] The working phone exposes the LVTS reinit parameter; stock 308 ELF has no __param section, unlike the stored patched module.
      This proves a module-interface difference, not whether 308 resume is broken.
      Do not equate stock DLKM selection with retaining the earlier fix; full
      device-module hashes are inaccessible to shell.

The audit is read-only on the phone and does not replace a server build or boot test.
