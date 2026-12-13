# Fenrir baseline for emerald / HyperOS 3 / kernel 6.12

Every complete ROM installation must carry the pinned Fenrir LK. The private
vendor snapshot supplies `radio/lk.img`; its existing checked radio rule copies
it to `PRODUCT_OUT/lk.img`, target-files `RADIO/lk.img`, and the A/B OTA `lk`
partition. `AB_OTA_PARTITIONS` already includes `lk` via BoardConfigVendor.mk.
The existing radio rule checks the prebuilt checksum. No builder-local Telegram
download or post-build ZIP replacement is required.

The current local vendor input is `emerald-hos3-fenrir.bin` supplied by the
maintainer from https://t.me/BerkasEmerald/491 . SHA-256:
`1029797ece24354d3323025d9ccf7d5e5238e9f2af34a0c87151b7c11a8c9ca6`.
Credits: @matrix_5858; @R0rt1z2 for Fenrir; @puuuuuh for inline Secure Boot policy
patches; @fakeripage and @coconutmjlk for testing. These are upstream credits,
not evidence of a successful test with this EvoX port.

## AVB generation

The AVB configuration matches [xaveroprjkt/device_xiaomi_emerald at
059c4e806f5b47fff8461b908af1b967ae66bb5f](https://github.com/xaveroprjkt/device_xiaomi_emerald/blob/059c4e806f5b47fff8461b908af1b967ae66bb5f/BoardConfig.mk):

- top-level `flags=1` (hashtree verification disabled);
- rollback index 0; chain locations boot=3, vbmeta_system=1, vbmeta_vendor=2;
- vbmeta_system includes product, system and system_ext;
- vbmeta_vendor includes vendor and vendor_dlkm;
- boot and chained vbmeta use the RSA2048 test key and SHA256_RSA2048;
- SHA-256 footer arguments for product, system, system_ext, vendor and vendor_dlkm;
- GSI AVB keys are placed in vendor_boot.

The main vbmeta signing key uses the same platform default as the reference
(RSA4096 unless the build's key configuration overrides it). No additional
system_dlkm footer override is applied. Our extra system_dlkm/odm_dlkm partitions
remain actual build inputs, with their descriptors in top-level vbmeta.

The standard build generates all three vbmeta images from our current partition
images, including the private snapshot's vendor_dlkm prebuilt. It does not copy
third-party LineageOS hashes, fingerprints or downloaded vbmeta images. Changing
the vendor_dlkm footer argument does not rewrite a prebuilt image; its existing
SHA-256 descriptor is included from that image by the normal build rule.

## Maintaining the prebuilt

Fenrir directly replaces `vendor/xiaomi/emerald/radio/lk.img`. Its SHA-1 in
Android.mk and SHA-256 in SHA256SUMS describe the replacement. No additional
installer, build wrapper or custom packaging rule is needed.

Stock extraction restores stock firmware, so preserve/reapply the Fenrir LK
replacement and refresh its checksums when maintaining the vendor snapshot.
When publishing, commit the vendor snapshot and update its pinned revision in
both manifests alongside this device tree. Keep binaries in the private vendor
project.

Normal complete A/B installation updates LK in the destination slot. Installing
individual images requires flashing lk.img as well. A server build and actual
device boot test remain required; no automatic data wipe is added.
