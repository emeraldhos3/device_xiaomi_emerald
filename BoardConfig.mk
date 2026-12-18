#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#
# Vendor inputs: HyperOS 3 Global OS3.0.308.0.WNFMIXM, supplied by the private
# vendor snapshot. Kernel/DTB and ramdisk modules match the existing kernel tree.
# Historical notes below describe the original 305 bring-up where explicitly stated.
#

DEVICE_PATH := device/xiaomi/emerald
KERNEL_PATH := device/xiaomi/emerald-kernel
IMAGES_PATH := vendor/xiaomi/emerald/prebuilt/images

# Architecture (mt6789: 2x Cortex-A76 + 6x Cortex-A55; as LineageOS daylight/jagar, xelex/Q25)
TARGET_ARCH := arm64
TARGET_ARCH_VARIANT := armv8-2a
TARGET_CPU_ABI := arm64-v8a
TARGET_CPU_ABI2 :=
TARGET_CPU_VARIANT := generic
TARGET_CPU_VARIANT_RUNTIME := cortex-a76

TARGET_2ND_ARCH := arm
TARGET_2ND_ARCH_VARIANT := armv8-2a
TARGET_2ND_CPU_ABI := armeabi-v7a
TARGET_2ND_CPU_ABI2 := armeabi
TARGET_2ND_CPU_VARIANT := generic
TARGET_2ND_CPU_VARIANT_RUNTIME := cortex-a55

# A/B
AB_OTA_UPDATER := true

AB_OTA_PARTITIONS += \
    boot \
    dtbo \
    odm_dlkm \
    product \
    system \
    system_dlkm \
    system_ext \
    vbmeta \
    vbmeta_system \
    vbmeta_vendor \
    vendor \
    vendor_boot \
    vendor_dlkm

# Bootloader
TARGET_BOOTLOADER_BOARD_NAME := emerald
TARGET_NO_BOOTLOADER := true

# Boot image (stock: boot header v4, kernel at 0x40000000, ramdisk at 0x66f00000,
# tags/dtb at 0x47c80000, page size 4096)
BOARD_BOOT_HEADER_VERSION := 4
BOARD_KERNEL_BASE := 0x3fff8000
BOARD_KERNEL_OFFSET := 0x00008000
BOARD_KERNEL_PAGESIZE := 4096
BOARD_RAMDISK_OFFSET := 0x26f08000
BOARD_KERNEL_TAGS_OFFSET := 0x07c88000
BOARD_DTB_OFFSET := 0x07c88000

BOARD_MKBOOTIMG_ARGS := --ramdisk_offset $(BOARD_RAMDISK_OFFSET)
BOARD_MKBOOTIMG_ARGS += --tags_offset $(BOARD_KERNEL_TAGS_OFFSET)
BOARD_MKBOOTIMG_ARGS += --dtb_offset $(BOARD_DTB_OFFSET)
BOARD_MKBOOTIMG_ARGS += --header_version $(BOARD_BOOT_HEADER_VERSION)

# Stock vendor_boot command line and bootconfig
BOARD_KERNEL_CMDLINE := bootopt=64S3,32N2,64N2
BOARD_BOOTCONFIG := \
    kernel.rcu_nocbs=all \
    kernel.rcutree.enable_rcu_lazy=1 \
    kernel.rcupdate.rcu_cpu_stall_cputime=1

# LK only forwards vendor_boot. Enabled by build/patches/build-make.patch;
# the generic ramdisk is merged into its platform fragment, including target-files.
ifneq ($(shell grep -Fq BOARD_MOVE_GENERIC_RAMDISK_TO_VENDOR_BOOT $(BUILD_SYSTEM)/Makefile && echo true),true)
$(error Run device/xiaomi/emerald/build/apply-patches.sh after repo sync)
endif
ifneq ($(shell grep -Fq EMERALD_BACKLIGHT_12BIT frameworks/base/services/core/java/com/android/server/lights/LightsService.java && echo true),true)
$(error Run device/xiaomi/emerald/build/apply-patches.sh after repo sync for the MTK backlight contract)
endif
BOARD_MOVE_GENERIC_RAMDISK_TO_VENDOR_BOOT := true
BOARD_VENDOR_LINKER_CONFIG_EXCLUDED_STUB_LIBS := libcamera_metadata
# Both vendor_boot fragments must use the same compression. Verified on GKI 6.12.38.
ifneq ($(shell grep -Fq BOARD_RAMDISK_USE_ZSTD $(BUILD_SYSTEM)/Makefile && echo true),true)
$(error Run device/xiaomi/emerald/build/apply-patches.sh for Zstandard ramdisks)
endif
BOARD_RAMDISK_USE_ZSTD := true

# Display (stock ro.sf.lcd_density)
TARGET_SCREEN_DENSITY := 480

# HWUI on Vulkan, as on the stock 305 vendor (ro.hwui.use_vulkan=true). The build writes this prop
# into the vendor build.prop only (ADDITIONAL_VENDOR_PROPERTIES, sysprop_config.mk); without the flag
# it is empty, and a vendor image we build ourselves would turn HWUI back to SkiaGL — the stock
# partition we ship today keeps Vulkan through its own build.prop (device.mk, RenderEngine note).
TARGET_USES_VULKAN := true

# Health: LineageOS charging control switches the charger input off and on (no bypass). The build
# flags below are for hardware/lineage/interfaces/health/aidl/default, which device.mk now installs
# (task B103); prebuilts/lineage-health stays only for the 2.23 line of patch-images.py.
$(call soong_config_set,lineage_health,charging_control_charging_path,/sys/class/power_supply/battery/input_suspend)
$(call soong_config_set,lineage_health,charging_control_charging_enabled,0)
$(call soong_config_set,lineage_health,charging_control_charging_disabled,1)
$(call soong_config_set_bool,lineage_health,charging_control_supports_bypass,false)

# Init: product identity (brand / model / marketname / fingerprint) by hardware SKU, as the stock
# vendor picks build_${ro.boot.product.hardware.sku}.prop for its own partition (libinit/)
$(call soong_config_set,libinit,vendor_init_lib,//$(DEVICE_PATH):init_emerald)

# ION: the stock MediaTek vendor blobs (camera, codec2, gralloc, libdmabufheap users) call the
# legacy ION API (ion_open/ion_alloc/ion_share...), while Android 17 builds the modern
# implementation by default. The flag is declared by libion (select in system/memory/libion) and
# shared by libdmabufheap, so both switch together; the device tree must not ship a stock libion.
$(call soong_config_set_bool,libion,legacy_impl,true)

# Kernel: certified GKI android16-6.12, KMI generation 5; see kernel README.
BOARD_USES_GENERIC_KERNEL_IMAGE := true
BOARD_KERNEL_IMAGE_NAME := Image.lz4
TARGET_PREBUILT_KERNEL := $(KERNEL_PATH)/Image.lz4
TARGET_PREBUILT_KERNEL_HEADERS := $(KERNEL_PATH)/kernel-uapi-headers.tar.gz

BOARD_INCLUDE_DTB_IN_BOOTIMG := true
BOARD_PREBUILT_DTBIMAGE_DIR := $(KERNEL_PATH)/dtb
BOARD_KERNEL_SEPARATED_DTBO := true
BOARD_PREBUILT_DTBOIMAGE := $(IMAGES_PATH)/dtbo.img

# Kernel modules: vendor ramdisk remains stock; system_dlkm is rebuilt from
# the modules signed for our exact GKI release. Vendor/ODM DLKM remain stock.
EMERALD_RAMDISK_MODULES_DIR := $(KERNEL_PATH)/vendor_ramdisk
BOARD_VENDOR_RAMDISK_KERNEL_MODULES_LOAD := $(strip $(shell cat $(EMERALD_RAMDISK_MODULES_DIR)/modules.load))
BOARD_VENDOR_RAMDISK_RECOVERY_KERNEL_MODULES_LOAD := $(strip $(shell cat $(EMERALD_RAMDISK_MODULES_DIR)/modules.load.recovery))
BOARD_VENDOR_RAMDISK_KERNEL_MODULES := $(wildcard $(EMERALD_RAMDISK_MODULES_DIR)/*.ko)

# Partitions (stock sizes)
BOARD_FLASH_BLOCK_SIZE := 262144 # (BOARD_KERNEL_PAGESIZE * 64)
BOARD_BOOTIMAGE_PARTITION_SIZE := 67108864
BOARD_VENDOR_BOOTIMAGE_PARTITION_SIZE := 67108864
BOARD_DTBOIMG_PARTITION_SIZE := 8388608

# Stock super: 7516192768 bytes, groups main_a/main_b of 7505707008 bytes each
BOARD_SUPER_PARTITION_SIZE := 7516192768
BOARD_SUPER_PARTITION_GROUPS := main
BOARD_MAIN_SIZE := 7505707008
BOARD_MAIN_PARTITION_LIST := \
    odm_dlkm \
    product \
    system \
    system_dlkm \
    system_ext \
    vendor \
    vendor_dlkm

BOARD_PRODUCTIMAGE_FILE_SYSTEM_TYPE := erofs
BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE := erofs
BOARD_SYSTEM_EXTIMAGE_FILE_SYSTEM_TYPE := erofs
# Use ordinary LZ4 for all source-built EROFS partitions. The shipped GKI
# supports EROFS LZ4, but CONFIG_EROFS_FS_ZIP_ZSTD is disabled.
BOARD_PRODUCTIMAGE_EROFS_COMPRESSOR := lz4
BOARD_SYSTEMIMAGE_EROFS_COMPRESSOR := lz4
BOARD_SYSTEM_EXTIMAGE_EROFS_COMPRESSOR := lz4

TARGET_COPY_OUT_ODM_DLKM := odm_dlkm
TARGET_COPY_OUT_PRODUCT := product
TARGET_COPY_OUT_SYSTEM_DLKM := system_dlkm
TARGET_COPY_OUT_SYSTEM_EXT := system_ext
TARGET_COPY_OUT_VENDOR := vendor
TARGET_COPY_OUT_VENDOR_DLKM := vendor_dlkm

BOARD_USES_METADATA_PARTITION := true

-include vendor/lineage/config/BoardConfigReservedSize.mk

# Stock 308 DLKM images are included in the private vendor snapshot, so the build
# server needs no stock download or image patching step. The vendor partition
# itself is built from the extracted files, see "vendor image" below.
# Vendor/ODM use the unmodified 308 DLKM images; system_dlkm uses ACK below.
# The 305-specific
# LVTS replacement is not applied implicitly; revalidate it before enabling it.
BOARD_PREBUILT_VENDOR_DLKMIMAGE := $(IMAGES_PATH)/vendor_dlkm.img
BOARD_PREBUILT_ODM_DLKMIMAGE := $(IMAGES_PATH)/odm_dlkm.img
# Signed GKI modules must travel with the kernel (Rust ABI and signing keys).
BOARD_SYSTEM_DLKMIMAGE_FILE_SYSTEM_TYPE := erofs
BOARD_SYSTEM_DLKMIMAGE_EROFS_COMPRESSOR := lz4
BOARD_SYSTEM_KERNEL_MODULES := $(wildcard $(KERNEL_PATH)/system_dlkm/*.ko)
BOARD_SYSTEM_KERNEL_MODULES_LOAD := $(strip $(shell cat $(KERNEL_PATH)/system_dlkm/modules.load))

# Vendor image: built from the blobs (vendor/xiaomi/emerald) as erofs, the same size and format as the
# stock 308 one (774062080 bytes, EROFS+LZ4).
BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := erofs
BOARD_VENDORIMAGE_EROFS_COMPRESSOR := lz4
BOARD_VENDORIMAGE_PARTITION_SIZE := 943718400

# Vendor image in target-files: the standard build switch (build/make/core/Makefile, copy-image-and-
# generate-map) that makes the packaging *depend* on the image this build produced and copy it into
# IMAGES/ instead of re-generating it from VENDOR/ with add_img_to_target_files. Without it target-files
# gets a second-generation image (fixed mtimes, new image UUID, APKs re-signed later by
# sign_target_files_apks), so the OTA could never carry the exact vendor.img of the build - that is what
# B91/B93 worked around by hand (zip -d + zip -X0 of the tested image). The package target-files built
# this way is also what sign_and_package.sh verifies (KEEP_IMAGES=vendor + byte comparison).
# Switched on for the whole product: it also copies system/product/system_ext images into target-files;
# signing still drops and rebuilds those from the re-signed directories, so only vendor is kept verbatim.
COPY_IMAGES_FOR_TARGET_FILES_ZIP := true

# Owner/group/mode of the vendor partition as the stock image has them (gid shell, 0751 directories),
# read from the image itself - see the file.
TARGET_FS_CONFIG_GEN := $(DEVICE_PATH)/configs/fs_config/emerald_fs_config

# Recovery (in vendor_boot; stock fstab and pixel format)
BOARD_INCLUDE_RECOVERY_RAMDISK_IN_VENDOR_BOOT := true
BOARD_MOVE_RECOVERY_RESOURCES_TO_VENDOR_BOOT := true
TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/rootdir/etc/fstab.mt6789
TARGET_RECOVERY_PIXEL_FORMAT := BGRA_8888
TARGET_USERIMAGES_USE_F2FS := true

# SELinux: LineageOS' MediaTek policy, included whole as daylight/jagar and xelex/Q25 do.
# Since 25.11 the vendor policy of the image is built by the platform, not taken from the stock image
# (option "the platform owns what it installs", the same rule as FROM_SOURCE in vendor-blobs/list.py:
# the selinux files are install rules of system/sepolicy, two rules for one path do not pass kati).
# So the MediaTek vendor .te is compiled in after all - the empty list that kept the stock policy was
# the reason it was not. This is the part that needs a boot test: type names come from the MediaTek
# source policy while the binaries are stock 305 (Android 16), a mismatch shows up as init denials.
include device/mediatek/sepolicy_vndr/SEPolicy.mk

# Our own vendor policy dir: file_contexts for stock blobs whose type exists in the MediaTek policy
# but whose path pattern is missing there (59 paths, found by vendor-diff 28.11). Needs the vendor
# policy (hal_*_default_exec), hence BOARD_VENDOR_SEPOLICY_DIRS and not the system_ext private dir.
BOARD_VENDOR_SEPOLICY_DIRS += $(DEVICE_PATH)/sepolicy/vendor

# Compat map of the system_ext public types for the stock vendor's 202504 policy (see the file)
SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS += $(DEVICE_PATH)/sepolicy/private

# HyperOS 3 OS3.0.308.0.WNFMIXM donor SPL, verified in vendor/build.prop
# and AVB properties com.android.build.{boot,vendor}.security_patch. The kernel
# originally came from this donor. Keep this conservative declared SPL for the
# compatible ACK update; its release date alone does not establish a newer SPL.
# Android/platform SPL remains owned by EvoX.
BOOT_SECURITY_PATCH := 2026-09-05
VENDOR_SECURITY_PATCH := 2026-09-05

# Android Verified Boot: match xaveroprjkt/device_xiaomi_emerald at
# 059c4e806f5b47fff8461b908af1b967ae66bb5f. Descriptors come from our images.
BOARD_AVB_ENABLE := true
BOARD_AVB_ROLLBACK_INDEX := 0
BOARD_AVB_MAKE_VBMETA_IMAGE_ARGS := --flags 1
BOARD_MOVE_GSI_AVB_KEYS_TO_VENDOR_BOOT := true

# Build vbmeta_system
BOARD_AVB_VBMETA_SYSTEM := product system system_ext
BOARD_AVB_VBMETA_SYSTEM_ALGORITHM := SHA256_RSA2048
BOARD_AVB_VBMETA_SYSTEM_KEY_PATH := external/avb/test/data/testkey_rsa2048.pem
BOARD_AVB_VBMETA_SYSTEM_ROLLBACK_INDEX := 0
BOARD_AVB_VBMETA_SYSTEM_ROLLBACK_INDEX_LOCATION := 1

# Build vbmeta_vendor
BOARD_AVB_VBMETA_VENDOR := vendor vendor_dlkm
BOARD_AVB_VBMETA_VENDOR_ALGORITHM := SHA256_RSA2048
BOARD_AVB_VBMETA_VENDOR_KEY_PATH := external/avb/test/data/testkey_rsa2048.pem
BOARD_AVB_VBMETA_VENDOR_ROLLBACK_INDEX := 0
BOARD_AVB_VBMETA_VENDOR_ROLLBACK_INDEX_LOCATION := 2

BOARD_AVB_BOOT_KEY_PATH := external/avb/test/data/testkey_rsa2048.pem
BOARD_AVB_BOOT_ALGORITHM := SHA256_RSA2048
BOARD_AVB_BOOT_ROLLBACK_INDEX := 0
BOARD_AVB_BOOT_ROLLBACK_INDEX_LOCATION := 3

BOARD_AVB_PRODUCT_ADD_HASHTREE_FOOTER_ARGS += --hash_algorithm sha256
BOARD_AVB_SYSTEM_ADD_HASHTREE_FOOTER_ARGS += --hash_algorithm sha256
BOARD_AVB_SYSTEM_EXT_ADD_HASHTREE_FOOTER_ARGS += --hash_algorithm sha256
BOARD_AVB_VENDOR_ADD_HASHTREE_FOOTER_ARGS += --hash_algorithm sha256
BOARD_AVB_VENDOR_DLKM_ADD_HASHTREE_FOOTER_ARGS += --hash_algorithm sha256

# VINTF: the device manifest, its fragments and the compatibility matrix are the stock 305 ones inside the
# vendor partition (blobs in vendor/xiaomi/emerald). They are installed as plain files, not as VINTF
# declarations of this build: they describe a vendor we do not compile, so the build must not validate or
# merge them, and their file names (manifest.xml, android.hardware.audio.service-aidl.xml, ...) already
# belong to modules of the source tree. This is the switch the build offers for exactly that case.
# Same for the ELF files: the vendor binaries and libraries are prebuilts from the stock image, installed
# as files, they do not participate in the build (no shared_libs of their own, no stripping).
BUILD_BROKEN_VINTF_PRODUCT_COPY_FILES := true
BUILD_BROKEN_ELF_PREBUILT_PRODUCT_COPY_FILES := true
# Allow stock vendor blobs (libaedv, libladder, 15 soundfx/*.so) to override platform/MTK install rules.
BUILD_BROKEN_DUP_RULES := true

# Framework matrices: stock system and product fragments (Xiaomi/MediaTek vendor HALs).
DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE := \
    $(DEVICE_PATH)/vintf/framework_compatibility_matrix_system.xml \
    $(DEVICE_PATH)/vintf/framework_compatibility_matrix_product.xml

# Inherit the proprietary files
include vendor/xiaomi/emerald/BoardConfigVendor.mk
