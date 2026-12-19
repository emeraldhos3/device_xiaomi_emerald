# Emerald torch strength

The ROM builds `libemerald_torch` from `TorchStrength.cpp` with Soong. No
precompiled shim, KSU, camera capture session or renamed camera executable is
needed. The service uses the MediaTek camerahalserver at its standard path.

## Runtime path

SystemUI's existing flashlight-strength dialog calls CameraManager, which calls
the vendor AIDL camera provider. The extraction fixup adds a `DT_NEEDED` entry for
`libemerald_torch.so` to camerahalserver. Bionic ignores `LD_PRELOAD` in the
service's secure execution mode. The shim exports five audited vendor hooks,
preserves the original `setTorchMode` resource arbitration, extends flash
metadata, and sends current requests to
`/sys/module/emerald_torch/parameters/current_ua`.

The `emerald_torch` adapter calls the existing `hq_led_class` exports for NU6601.
It is packaged separately at `/vendor/lib/modules-extra/emerald_torch.ko` and
loaded by the stock MediaTek module loader after the main module list and before
it signals `vendor.all.modules.ready=1`. Init then sets cameraserver:camera/0660
in post-fs-data. SELinux grants the camera HAL domain access to the separately
labelled parameter.

Rear physical camera 0 and rear logical camera 4 share the flash. Both advertise
12 levels, with default 5 (100 mA). The table is expressed in microamps:

```c
{ 50000, 62500, 75000, 87500, 100000, 112500,
  125000, 150000, 175000, 200000, 237500, 275000 }
```

The adapter accepts only these values or zero. The maximum is 275 mA. The
vendor LED API takes integer mA and floors to 12.5 mA register steps; the adapter
rounds up to integer mA at that boundary, so 62500 uA is passed as 63 mA and maps
exactly to the nominal 62.5 mA register code. All twelve table values map exactly
to NU6601 steps. These are nominal settings, not physical current measurements.
Default 100 mA preserves the old 110 mA request's quantized output. Off resets
reported strength to default. Vendor off/unavailable callbacks clear the cached
current. The capture-flash current path remains unmodified.

## Vendor ABI guard

The constructor's camera instance ID at offset 0x78 is only read after verifying
the GNU Build ID of the library owning the original characteristics method:

- Library: `vendor/lib64/mt6789/libmtkcam_hal_aidl_device.so`
- GNU Build ID: `64b28a14dc57b40ef0dc078cdcb0a5ff`
- SHA256: `deaccf98d0fea3369e8fff2ae9a3fddc37db7d4d188503bb6c3e95de107ec655`

A different Build ID or missing/inaccessible kernel parameter leaves the original
methods in control and does not advertise extra levels. A missing preload library
or unresolved runtime dependency prevents camerahalserver from starting. When
updating camera blobs, re-audit the methods, calling conventions, ID field,
callbacks and metadata before changing the expected Build ID.

## QS and build integration

Run `device/xiaomi/emerald/build/apply-patches.sh` after repo sync. Its separate
`frameworks-base-torch.patch` provides the framework resource opt-in and prefers
adjustable back cameras in SystemUI. Emerald's framework overlay opts in. Build
framework-res, SystemUI and the overlay together; the new resource is not an
independent overlay update. BoardConfig detects the missing opt-in patch.

`proprietary-files.txt` excludes stock camerahalserver.rc so regenerated vendor
makefiles cannot conflict with the source-owned service rc. Device product rules
include the shim, service rc and kernel adapter. Kernel source/rebuild instructions
live in `device/xiaomi/emerald-kernel/modules/emerald_torch/README.md`.

## Local validation

For partial checkouts, `check-build.sh ANDROID_SOURCE NDK_ROOT AIDL_BIN DONOR_LIB64 OUT`
generates the real frozen v3 CameraMetadata header, compiles/links the arm64 shim
with warnings as errors, and verifies that exactly five hooks are exported.
ANDROID_SOURCE must contain hardware/interfaces, frameworks/native, system/media
and system/core; DONOR_LIB64 supplies compatible libbinder_ndk.so and
libcamera_metadata.so. The standalone check uses static NDK libc++; the ROM uses
Soong's normal shared libc++ and generated AIDL dependency.

The earlier eight-level KSU prototype was confirmed on-device. The twelve-level
adapter/shim were subsequently activated through debug systemless module 0.3,
without a reboot. CameraManager reports max=12/default=5 on rear cameras 0 and 4.
SystemUI was restarted; the torch was left off for the user to test the slider.
This ROM integration has passed standalone shim/module compilation, kernel ABI
checks, resource compilation and patch checks. A host test exercises the actual
kernel parameter callbacks with mocked LED calls, checking all twelve register
codes, read-back, rejected inputs and error/off/unload handling (ASan/UBSan). It has not yet been built as a
complete ROM, booted, or tested under the final compiled SELinux policy. The
partial checkout does not contain the full platform/MTK policy sources.
