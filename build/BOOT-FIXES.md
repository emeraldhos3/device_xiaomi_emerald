# EvoX cnb emerald: source integration for boot fixes 1–5

These changes prepare a new build from source. They do not modify an OTA ZIP,
boot image or vendor image. The previously patched images are diagnostic evidence,
not build inputs. Boot/hardware testing of a new server build is still required.

## Build integration

After each `repo sync`, before lunch:

```sh
./device/xiaomi/emerald/build/apply-patches.sh
./vendor/xiaomi/emerald/verify.sh
python3 device/xiaomi/emerald/build/verify-vendor-compat.py
```

The manifest's sync script runs the first two automatically. The source patch was
checked against Evolution-X/build cnb 75f33f854b8f750c46b5fd666457cea5c3636a65;
the vendor input pin is cea6a3af18d1154acbf5287b787346ec83ab5606. Applying the patch is
idempotent and stops on conflicting upstream changes. BoardConfig rejects a
checkout without the ramdisk support. The patch changes build/make sources and
releasetools; no build output is edited. Keep those local source changes when
syncing; if upstream conflicts, review/rebase the patch before building again.

1. `BOARD_MOVE_GENERIC_RAMDISK_TO_VENDOR_BOOT` omits `--ramdisk` from ordinary boot
   and merges generic first-stage init, snapuserd and the generic device nodes
   into vendor_boot's platform fragment. The recovery fragment stays separate.
   Vendor debug/test-harness images inherit the same generic payload. boot-debug
   is disabled because it assumes a generic boot ramdisk. Target-files puts the
   generic files under VENDOR_BOOT and records kernel-only boot metadata;
   releasetools preserves the layout/device nodes during image regeneration.
2. `vendor-platform-deps/libraries.json` records platform modules and their actual
   donor bitness from the 205+91 added-library inventory. `generate.py` produces
   216 single-dependency vendor anchors. One AIDL version per anchor avoids
   combining different versions into a single Soong dependency graph. Repo's
   linkfile exposes these device-owned definitions under
   `vendor/xiaomi/emerald-platform-deps`, satisfying `//vendor` visibility. Both
   manifests include the linkfile. No extra untracked server directory is needed.
3. `BOARD_VENDOR_LINKER_CONFIG_EXCLUDED_STUB_LIBS` filters camera metadata from
   vendor-provided stubs before `systemprovide` runs. The JSON fragment continues
   to export liboemcrypto. Other platform stubs remain eligible; no prebuilt
   linker.config.pb or duplicate install rule is introduced.
4. First-stage init skips a failed mount of a formattable partition; formatting
   belongs to second-stage fs_mgr, not first-stage init. The existing fstab keeps
   `wait,check,formattable,first_stage_mount`. Stock init.mt6789.rc runs
   `mount_all --early` on `fs` before `late-fs`/metadata-encrypted userdata.
   mke2fs and e2fsdroid are explicitly selected for the system. No unconditional
   format command is added. A blank-metadata boot still needs device validation;
   absence of mke2fs from the first-stage archive alone is not a defect.
5. The donor tinyxml2 ABI is installed as `libtinyxml2_emerald.so` for ARM32/64,
   with its SONAME and the audited blob consumers' DT_NEEDED renamed at extraction.
   Platform tinyxml2 keeps its name and implementation. Audio uses EvoX's existing
   `libaudioutils_shim`, added to the two audio-core implementations. The two AEE
   executables importing legacy C CRYPTO_MUTEX names gain
   `libemerald_crypto_compat`: six pthread_rwlock wrappers matching BoringSSL's
   pthread lock contract. The shim supplies no cryptographic operations and does
   not replace libcrypto. The selected donor thermald/hypsys executables do not
   directly import those legacy C symbols; do not infer direct consumers from a
   process name in a linker error. Explicit fixups are in compat/blob-fixups.json.

## Verification

```sh
python3 device/xiaomi/emerald/build/tests/test_boot_rules.py
python3 device/xiaomi/emerald/build/verify-vendor-compat.py --donor /path/to/308/dump
python3 device/xiaomi/emerald/vendor-platform-deps/generate.py
```

The make-rule tests execute extracted rules from the actual patched build/make
checkout; they exercise boot arguments, vendor ramdisk inputs/device nodes,
target-files placement, signing's HasRamdisk and vendor ramdisk reconstruction,
and target-scoped linker exclusions. They do not build a ROM.
The donor verifier re-extracts all 27 changed ELF inputs with the official
extract-utils/patchelf 0.18 operations and compares them byte for byte with the
private snapshot. Crypto lock semantics have a small concurrent host test in
`tests/crypto_mutex_test.cpp`; both Android architectures were cross-compiled.

Before accepting the server build, inspect actual boot/vendor_boot headers and
archives, generated vendor linker.config.pb, and ELF dependency/symbol closure
across vendor/lib{,64}, namespaces and exported APEX/LLNDK libraries. Then boot-test
with a correctly wiped metadata partition, verify KeyMint/Keystore startup, MTK
power and audio, and absence of the reported linker/CFI crashes. Source/static
checks cannot establish successful device boot or full ABI compatibility.

## Follow-up: fixes 6, 8 and 9 (13 December)

- The existing open awinic vibrator HAL from device commit 8b3f7c0 remains selected.
  The old Xiaomi AIDL binary, both stock init files and its vibratorfeature VINTF
  fragment are removed from extraction/private inputs so the image has one
  intended IVibrator implementation. Firmware and other proprietary interfaces
  remain available. Existing MTK policy supplies input-device rw/ioctl access.
  MTK power gains the missing AIDL netdagent lookup and labels for two boostfwk
  properties using its existing vendor_mtk_boostfwk_prop permission.
- Supplicant rc is device-owned and installs user wifi, group wifi inet keystore,
  capabilities NET_ADMIN NET_RAW. Its service semantics match the working phone;
  the old blob rc is removed so there is only one output rule.
- frameworks-base.patch implements the native 12-bit backlight contract selected
  by ro.miui.ui.version.code=1. It encodes DBV 1..4095 directly from float brightness,
  preserves zero/off, and leaves RGB/non-backlight lights unchanged. Stock lights
  HAL stays unpatched. The patch is applied/checked together with build/make.
  This matches the intended stock-HAL protocol rather than distributing the
  temporary patched light HAL used on the current phone. It needs a new build/boot
  test for actual brightness and HBM; no photometric luminance claim is made.

The Java conversion test compiles the conversion extracted from the actual patched
LightsService and checks monotonicity, all 4095 positive levels, off/clamping and
unchanged ordinary RGB encoding. The existing vibrator source passes an ARM64
NDK syntax check with the generated vibrator headers; this is not a full Soong
build or SELinux policy compilation.

### Signing deferred until the server is available

The guide's keys.sh belongs to Evolution-X/vendor_evolution-priv_keys-template.
Its keys.mk sets PRODUCT_DEFAULT_DEV_CERTIFICATE to
vendor/evolution-priv/keys/testkey (a locally generated private key, despite its
filename), and EvoX includes it optionally for Unofficial. keys.sh does not use
set -e, so a failed make_key/avbtool operation may be followed by later commands.
The exact old failure is unknown until the server's keys.mk, generated files and
resolved build variables can be inspected. Do not regenerate or replace existing
private keys on speculation. No signing configuration was changed in this follow-up.

### Temporary logger

Point 10 is now also a device source module, `emerald_bootlog`, selected only by
PRODUCT_PACKAGES_DEBUG (userdebug/eng). Its script and rc match the diagnostic
phone image, including the temporary su domain. It records dmesg/logcat/properties
under /metadata for 90 two-second iterations. It is not selected in user builds.

## Compatible ACK update (13 December)

The selected certified update is 6.12.38-android16-5, release
android16-6.12-2025-09_r40, published 20 November 2026, CI build 16966449, 4K pages.
All 203 vendor-ramdisk modules passed 8571 comparisons of imported kernel symbol
CRCs. Stock vendor/ODM DLKM showed no mismatching kernel CRCs. Stock system_dlkm's
rust_binder did mismatch, so the build now generates system_dlkm as EROFS/LZ4 from
82 signed modules from the same GKI release, with its own modules.load.
Image.lz4 and UAPI headers are pinned in the kernel repo alongside provenance,
checksums and gki.config. The platform build never downloads them or patches images.

The newest release 6.12.97 is android16-7, and all 203 ramdisk modules have kernel
CRC mismatches against it. It is not selected. A branch label alone therefore
does not establish compatibility across these released KMI generations.

No new image has been flashed or boot-tested. CRC matching does not replace
runtime checks of module signing/loading, recovery, storage, display, suspend and
hardware. Declared boot SPL remains the conservative donor value 2026-09-05;
a release timestamp alone is not evidence for a newer declared SPL.
