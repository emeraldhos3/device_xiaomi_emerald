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

The inherited lists and image checksums still describe **OS3.0.305.0.WNFMIXM**.
The local **OS3.0.308.0.WNFMIXM** fastboot package is a candidate new donor; its file
inventory, ABI requirements and firmware list still need to be audited. Do not
interpret a successful help/list parse as a completed migration or verified ROM.

`proprietary-files.txt` covers selected system-side files and vendor files.
`proprietary-firmware.txt` covers the listed firmware images. DLKM images used by
BoardConfig are separate inputs handled by `extract-images.sh` and `patch-images.py`;
those scripts still contain 305-specific hashes/patches. The new shell entry point
does not run them implicitly and must not silently apply them to 308.

Generated `proprietary/`, firmware and partition images are local outputs. Do not
add them to a public Git commit as part of this metadata-only workflow. No public
binary download service is configured by these scripts.

## Verification provenance

Integration was checked against official extract-utils commit
`cb1891793d55bc15f1b5b0ee9a2490c819f60d0f` (`lineage-24.0`). The engine remains a
platform dependency; this records the tested version rather than downloading tools
on each invocation.
