# EvoX cnb / emerald integration TODO

The goal is Evolution-X cnb (Android 17), with the standard EvoX platform and
standard shared LOS MTK projects. No local ROM build is authorized.

## Prepared

- [x] Confirm cnb Android 17 and official platform/product conventions.
- [x] Keep lineage_emerald product name and vendor/lineage path as required by EvoX.
- [x] Use EvoX GMS integration once; remove direct MindTheGapps inheritance.
- [x] Keep upstream Aperture; omit its old device patches/overlay, custom Dolby app and launcher/OTA customization.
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

- [ ] AEE consumers: inspect 308 imports before dropping diagnostic daemons/crypto wrappers.
- [ ] libaudioutils mutex_get_enable_flag: implement device-side compat only if needed.
- [ ] tinyxml2 old vendor ABI: deferred, not assumed compatible with the platform version.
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

- [ ] Base EvoX IVibrator lookup accepts default, whereas the device and 308
      manifest use vibratorfeature. Resolve the service contract before claiming
      working vibration; changing a VINTF name alone does not rename registration.
- [ ] 308 audio HAL imports mutex_get_enable_flag. EvoX already provides
      libaudioutils_shim in hardware/lineage/compat; evaluate adding it as a vendor
      package and ELF dependency instead of writing a new shim or forking system/media.
- [ ] Base EvoX AudioFlinger lacks the inherited simulate_device_connections property
      hook. The existing property is not evidence that the workaround is active.
- [ ] Base EvoX LightsService sends 8-bit RGB; the inherited 12-bit light-HAL setting
      requires a compatible implementation or an explicitly evaluated alternate path.
- [ ] 308 AEE binaries still import the legacy C CRYPTO_MUTEX names. Re-evaluate the
      diagnostic-daemon exclusion versus compatibility plan; do not delete libaedv
      solely because AEE daemons are diagnostic (HWC/power still depend on it).
- [ ] The working phone exposes the LVTS reinit parameter; stock 308 ELF has no __param section, unlike the stored patched module.
      This proves a module-interface difference, not whether 308 resume is broken.
      Do not equate stock DLKM selection with retaining the earlier fix; full
      device-module hashes are inaccessible to shell.

The audit is read-only on the phone and does not replace a server build or boot test.
