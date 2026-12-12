#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#

# HIDL CAS: HIDL is switched off on Android 16 (target-level 202504 > max-level 8 of
# android.hidl.manager, hwservicemanager disables itself), so the HIDL service
# android.hardware.cas@1.2-service that base_vendor.mk adds for PRODUCT_SHIPPING_API_LEVEL 33 cannot
# register at all: it dies every ~5 s ("Error while registering cas service" in crashbuf, 510 crashes
# in 78 minutes of log on 03.12). It also overrides com.android.hardware.cas, the AIDL APEX the stock
# 305 vendor ships. Switch the HIDL service off; base_vendor.mk adds the APEX independently.
#
# The switch has to be set here, not in BoardConfig.mk: product makefiles are evaluated first
# (build/make/core/envsetup.mk:351, product_config.mk) and BoardConfig only after them (:367,
# board_config.mk), so a value set there is still empty when base_vendor.mk is read. The line must
# stay above the first inherit-product, because base_vendor.mk comes in through it.
TARGET_REQUIRES_HIDL_CAS_HAL := false

# Evolution-X cnb uses lineage_* product names and vendor/lineage paths.
# Set these before common configuration is inherited: it reads WITH_GMS early.
WITH_GMS ?= true
EVO_BUILD_TYPE := Unofficial

# The EvoX common_mobile_full.mk uses this switch only to select its default
# Aperture application. Keep the vendor camera HAL/features; choose a camera app
# separately instead of pulling the LineageOS Aperture integration into this port.
PRODUCT_NO_CAMERA := true

# Inherit from those products. Most specific first.
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base_telephony.mk)

# Inherit from device makefile.
$(call inherit-product, device/xiaomi/emerald/device.mk)

# Inherit Evolution-X configuration (its manifest maps vendor_evolution here).
$(call inherit-product, vendor/lineage/config/common_full_phone.mk)

# Identity from the stock 308 props: ro.product.vendor.*, *_for_attestation, the odm
# ro.vendor.build.fingerprint (also the stock OTA post-build) and ro.build.description.
# These are the defaults (Redmi Note 13 Pro); libinit/init_emerald.cpp overrides brand, model,
# marketname, name and fingerprint at boot by hardware SKU (glb / glb_p POCO M6 Pro / glb_r).
PRODUCT_NAME := lineage_emerald
PRODUCT_DEVICE := emerald
PRODUCT_MANUFACTURER := Xiaomi
PRODUCT_BRAND := Redmi
PRODUCT_MODEL := 23117RA68G

PRODUCT_SYSTEM_NAME := emerald_global
PRODUCT_SYSTEM_DEVICE := emerald

PRODUCT_BUILD_PROP_OVERRIDES += \
    BuildDesc="missi-user 16 BP2A.250605.031.A3 OS3.0.308.0.WNFMIXM release-keys" \
    BuildFingerprint=Redmi/miodm_emerald/emerald:16/BP2A.250605.031.A3/OS3.0.308.0.WNFMIXM:user/release-keys \
    DeviceName=$(PRODUCT_SYSTEM_DEVICE) \
    DeviceProduct=$(PRODUCT_SYSTEM_NAME)
