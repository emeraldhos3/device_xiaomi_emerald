# Evolution-X cnb / emerald

Platform: [Evolution-X/manifest, cnb](https://github.com/Evolution-X/manifest/tree/cnb).
The checked manifest pins AOSP projects to `android-17.0.0_r1`; vendor_evolution
sets PRODUCT_VERSION_MAJOR=17. The source branch is suitable as the Android 17
base for this port. It is not a prebuilt or tested emerald ROM.

## Product conventions

Evolution-X deliberately maps its vendor_evolution project to `vendor/lineage`
and documents `lineage_<device>-cp2a-<variant>` lunch targets. Those names do not
mean a LineageOS ROM is being built: follow the platform's own conventions.

This device product is `lineage_emerald-cp2a-userdebug`. It inherits EvoX's
common_full_phone.mk and its GMS integration (`WITH_GMS ?= true`). There is no
second MindTheGapps vendor/gapps inheritance. Build type is Unofficial.

Google Partner Setup (`com.google.android.partnersetup`) is excluded by the
device's payload-free `emerald_no_partner_setup` module. Its Make overrides remove
`PartnerSetupPrebuilt` (the EvoX GMS full/mini name) and `GooglePartnerSetup` from
the installed module set, including required-module expansion. No replacement
APK is installed. On the first server build, verify that installed-files and
target-files contain neither PartnerSetup APK nor its odex/vdex artifacts;
this exclusion has only been checked statically in the local partial checkout.

Aperture is selected by EvoX's common_mobile_full.mk and uses the upstream source
from the manifest, without the old emerald Aperture patches. ApertureOverlayEmerald
enables auxiliary camera selection only; the old 60 fps configuration requiring
MediaTek HFPS patches is omitted. The existing camera HAL, VINTF and device feature
declarations are retained. XiaomiDolby is selected to control the stock vendor DAP
effect; its module overrides AudioFX and MusicFX. The old AudioFlinger Dolby
suspension workaround is not imported. App dependencies, effect activation and
persistence during playback still need a full build and device validation.
The Launcher overlay, inherited Updater overlay and the old RamDll OTA endpoint
are not selected.

The original directories remain in the fork history/source for reference. Their
presence is not an instruction to install them or to replace EvoX applications.

## New build server checkout

Run the following on the **build server**, from a new Android checkout directory:

```bash
repo init -u https://github.com/emeraldhos3/manifest -b cnb --git-lfs
repo sync -c -j4 --jobs-checkout=1 --no-clone-bundle --no-tags
./device/xiaomi/emerald/build/apply-patches.sh
./vendor/xiaomi/emerald/verify.sh
```

The published [emeraldhos3 manifest](https://github.com/emeraldhos3/manifest/tree/cnb)
is a real fork of the official Evolution-X cnb manifest and includes our five
projects directly. Its README provides separate Ubuntu 24.04 environment setup
and source-sync scripts, terminal completion/failure alerts, and authentication
instructions. Neither script starts a build.

Do not add this device's additive local manifest on top of emeraldhos3/manifest:
that would duplicate its integrated projects. The local manifest remains available
for someone intentionally using an unmodified official EvoX manifest instead.

The private vendor project requires GitHub SSH read access on the server. No token
is embedded in the manifest. The vendor snapshot itself uses ordinary Git, not LFS;
`--git-lfs` follows Evolution-X's instructions for its complete base platform.

Do not also install the private repository's vendor-only manifest or manually clone
another project onto one of these paths. The combined manifest already supplies:

| Checkout path | Source |
|---|---|
| device/xiaomi/emerald | emeraldhos3/device_xiaomi_emerald, evox-cnb |
| device/xiaomi/emerald-kernel | emeraldhos3/kernel_xiaomi_emerald, pinned 84b9d37 (GKI 6.12.38 / KMI 5) |
| vendor/xiaomi/emerald | private emeraldhos3/vendor_xiaomi_emerald, pinned 5303076 (Fenrir LK) |
| hardware/mediatek | official LineageOS/android_hardware_mediatek, lineage-24.0 |
| device/mediatek/sepolicy_vndr | official LineageOS/android_device_mediatek_sepolicy_vndr, lineage-24.0 |

All platform projects, including build/Soong/frameworks/interfaces, remain those
selected by the official EvoX manifest. Its existing Google interfaces/Pixel,
Lineage compatibility/interfaces, SDK and extract-utils projects are not duplicated.
A complete source snapshot should ultimately pin all moving platform revisions.

## First server build

The vendor snapshot includes Fenrir as `radio/lk.img`; the existing radio rule
packages it in every complete A/B OTA. See [AVB and Fenrir packaging](build/AVB-FENRIR.md).

Only after source synchronization, and **only on the build server**:

```bash
source build/envsetup.sh
lunch lineage_emerald-cp2a-userdebug
m evolution
```

The commands follow the official cnb README, with the emerald product and an
initial userdebug variant. They are instructions, not commands run on the local PC.
For an existing checkout, inspect its local manifests and uncommitted changes
before changing branch/remotes or synchronizing; this document does not prescribe
force-sync or discarding work.

## What was checked without a build

- official cnb manifest and vendor configuration inspected;
- supplemental manifest XML and project paths checked against included base XMLs;
- added LOS MTK branches and pinned private/kernel revisions checked;
- selected resource definitions checked in EvoX sources; inherited
  config_hidden_refresh_rates and config_udfpsListenWhenOccluded removed because
  the checked target configuration lacks them;
- original donor identity strings in product/libinit updated to 308;
- existing private vendor payload remains the previously verified 308 snapshot.

Neither envsetup/lunch, Soong, Ninja, Gradle nor ROM compilation has been run on
the local PC. No full Android platform sync was performed here.

## Remaining integration work

See TODO-EVOX.md. The old device integration was developed with emerald-specific
platform/MTK forks; choosing standard EvoX/LOS projects does not prove that its
remaining assumptions hold. The first server build must resolve actual variant,
module/install-path, SELinux and VINTF issues. Existing tinyxml2, crypto/audio ABI
compatibility and Wi-Fi vendor-path concerns remain open. No old platform patch
set has been silently applied to EvoX.

The source integration described in build/BOOT-FIXES.md now supplies 12-bit
LightsService support, vendor dependency anchors and targeted tinyxml2/audio/crypto
compatibility. Run build/apply-patches.sh after sync. These changes still require
a fresh server build/device test. Audio-simulation/GED hooks remain separate
unresolved platform assumptions; resource overlays do not implement them.
The mi_display rule is now provided by rootdir/etc/ueventd.emerald.rc at
vendor/odm/etc/ueventd.rc, using the standard ODM import. It still needs a boot
test. Stock-DLKM LVTS behavior remains pending; successful compilation alone will
not validate fingerprint or thermal.

## Source references inspected (12 December 2026)

- Evolution-X/manifest: ce94933245f9b1a908cc72b1c85e76b734f093f9;
- Evolution-X/vendor_evolution cnb head at check: 5dbb81313a5663660c5366aa52adc6a1fc7e303b;
- official cnb README: lunch release `cp2a`, build goal `evolution`;
- vendor_evolution config/{common_full_phone,common_mobile_full,common,version}.mk;
- Evolution-X frameworks_base and packages_apps_Settings cnb resource configuration.

These record review inputs, not an immutable lock of the whole EvoX platform.

## ADB comparison

See [ADB-READINESS-AUDIT.md](ADB-READINESS-AUDIT.md). The connected device runs
LineageOS 24 / Android 17, not the new EvoX/308 combination. Its runtime confirms
several hardware contracts that the base EvoX integration must still satisfy.
The report distinguishes verified layout matches, confirmed compatibility gaps
and checks blocked by the non-root ADB shell.

## GKI update and retained bring-up logger

The pinned kernel now uses certified Google GKI 6.12.38-android16-5 and its signed
system_dlkm module set (build 16966449). The build generates system_dlkm as EROFS
with LZ4; vendor/ODM DLKM and vendor ramdisk modules stay donor inputs. Run
`python3 device/xiaomi/emerald-kernel/verify-gki.py` to verify the pinned files.
The newer 6.12.97/android16-7 release fails our vendor module CRC comparison and
is not selected. Detailed provenance is in the kernel repo's gki-release.json.

The temporary bootlog service/script is selected in userdebug/eng via
PRODUCT_PACKAGES_DEBUG. It survives rebuilding the images from source; no OTA
patching step is required. Remove it once bring-up diagnostics are no longer
needed. A new ROM build and actual device boot/module/hardware validation remain
required before claiming the kernel update works on emerald.
