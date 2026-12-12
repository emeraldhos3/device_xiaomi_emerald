# EvoX cnb / emerald integration TODO

The goal is Evolution-X cnb (Android 17), with the standard EvoX platform and
standard shared LOS MTK projects. No local ROM build is authorized.

## Prepared

- [x] Confirm cnb Android 17 and official platform/product conventions.
- [x] Keep lineage_emerald product name and vendor/lineage path as required by EvoX.
- [x] Use EvoX GMS integration once; remove direct MindTheGapps inheritance.
- [x] Stop selecting Aperture, its overlay, custom Dolby app and launcher/OTA customization.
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
- [ ] Move mi_display subsystem/permissions into device-owned vendor ueventd configuration.
- [ ] Revalidate stock 308 LVTS suspend/resume behavior; 305 binary replacement is not applied.
- [ ] Boot/hardware tests: display/brightness, camera, fingerprint, calls/IMS, audio, Wi-Fi,
      sensors, charging and thermal. Compilation alone does not close these items.

No new framework forks are planned. Use device configuration/compat modules where
appropriate; justify any minimal platform patches with actual failures. Aperture
and Lineage UI customization are not port goals. Choose a separate camera app later.
