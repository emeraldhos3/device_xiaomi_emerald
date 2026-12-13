# Proprietary file extraction

Only extraction metadata and our integration scripts are published here. The selected
proprietary files are read from a donor supplied locally by the person building the ROM.
The name `proprietary` does not grant redistribution rights for those files.

## Implementation

Extraction, file-list parsing, fixups and generation of vendor makefiles/Android.bp use
[LineageOS extract-utils](https://github.com/LineageOS/android_tools_extract-utils),
branch `lineage-24.0`. The module declaration in `extract-files.py` follows its
[official single-device template](https://github.com/LineageOS/android_tools_extract-utils/blob/lineage-24.0/templates/single-device/extract-files.py).
There is no bundled copy or fork of the extraction engine.

Current LineageOS uses the Python backend. `extract-files.sh` is a small shell entry
point that selects that backend and resolves it relative to the Android checkout,
so it also works when called outside the device directory. It forwards arguments
unchanged. The older `lineage-22.1` shell extraction engine is deliberately not mixed
with the current Python file-list/generator implementation.

## Checkout layout

```text
<android-root>/
  device/xiaomi/emerald/
    extract-files.sh
    extract-files.py
    setup-makefiles.sh
    proprietary-files.txt
    proprietary-firmware.txt
  tools/extract-utils/          # official LineageOS project
  prebuilts/extract-tools/      # tools required by the operations being used
  prebuilts/clang/host/linux-x86/llvm-binutils-stable/
  vendor/xiaomi/emerald/        # local extraction output
```

Use the platform manifest to obtain extract-utils and its tool dependencies. The
repo name `proprietary_vendor_xiaomi_emerald` maps to checkout path
`vendor/xiaomi/emerald`; it is not the path passed as extraction input.

## Usage

From the Android root:

```bash
# Show the official backend's options without accessing a donor or device.
./device/xiaomi/emerald/extract-files.sh --help

# Extract from a locally prepared partition dump, including firmware if present.
./device/xiaomi/emerald/extract-files.sh /absolute/path/to/dump

# Extract files from a dump without firmware.
./device/xiaomi/emerald/extract-files.sh --skip-firmware /absolute/path/to/dump

# Extract from a connected device; ensure the donor is the intended stock build.
./device/xiaomi/emerald/extract-files.sh adb

# Regenerate build descriptions using files already extracted locally.
./device/xiaomi/emerald/setup-makefiles.sh
```

A prepared dump contains partition directories such as `system/`, `system_ext/`
and `vendor/` with their original relative paths. For firmware, the names and
locations must match what extract-utils expects for `proprietary-firmware.txt`.
The list currently names `preloader_raw.img`; a fastboot donor may instead call
that input `preloader_emerald.bin`. Prepare a separate staging dump with the
required name rather than renaming the original donor file.

Default extraction cleans the generated vendor directory; use the official
`--no-cleanup` option when intentionally retaining previous output. Read `--help`
for the current option set. `setup-makefiles.sh` requires a populated vendor output;
it does not fetch or extract missing blobs.

## Donor status and image handling

The file inventory and firmware inputs now select **OS3.0.308.0.WNFMIXM**.
LK is an explicit exception in the final build snapshot: install the pinned
Fenrir prebuilt in `vendor/xiaomi/emerald/radio/lk.img` and refresh its checksums
after stock extraction, as described in [AVB-FENRIR.md](build/AVB-FENRIR.md).
The legacy image-patching checksums still describe **OS3.0.305.0.WNFMIXM**.
Inventory/extraction checks do not establish ABI compatibility or a verified ROM.

`proprietary-files.txt` covers selected system-side files and vendor files.
`proprietary-firmware.txt` covers the listed firmware images. DLKM images used by
BoardConfig are now supplied by the private snapshot. Legacy `extract-images.sh`
and `patch-images.py` still contain 305-specific hashes/patches. The new shell entry point
does not run them implicitly and must not silently apply them to 308.

Generated `proprietary/`, firmware and partition images are local outputs. Do not
add them to a public Git commit as part of this metadata-only workflow. No public
binary download service is configured by these scripts.

## Verification provenance

Integration was checked against official extract-utils commit
`cb1891793d55bc15f1b5b0ee9a2490c819f60d0f` (`lineage-24.0`). The engine remains a
platform dependency; this records the tested version rather than downloading tools
on each invocation.

## Private build-server snapshot (308)

Authorized builders can clone `emeraldhos3/vendor_xiaomi_emerald`, branch
`hyperos-3.0.308`, into `vendor/xiaomi/emerald`. It supplies the extracted files,
generated build descriptions, firmware and stock DLKM images. No stock download
or extraction is needed on the build server. See that repository's README for
integrity verification and authentication.

The 308 inventory differs from the inherited selection by 14 removed codec files.
The file list now omits those paths and maps normalized `odm/` sources back to
installed `vendor/odm/` destinations, as required by the current official backend.
This inventory migration does not prove complete platform ABI compatibility.

The current BoardConfig points to the private snapshot's unmodified 308 DLKM set.
Do not run the legacy `extract-images.sh`/`patch-images.py` with their 305-specific
hashes to prepare this snapshot. Revalidating the LVTS replacement is a separate
step. The original 308 vendor image supplies the vendor partition size and security
patch level. The public kernel tree remains a separate dependency.
