# SPDX-License-Identifier: Apache-2.0

LOCAL_PATH := $(call my-dir)

ifeq ($(TARGET_DEVICE),emerald)
include $(CLEAR_VARS)
LOCAL_MODULE := emerald_no_partner_setup
LOCAL_MODULE_TAGS := optional
include $(BUILD_PHONY_PACKAGE)

# BUILD_PHONY_PACKAGE does not export LOCAL_OVERRIDES_PACKAGES. Register
# overrides explicitly for build/make's product-installed-files resolution,
# including packages pulled in through inherited GMS or required modules.
# This module has no installed payload; no replacement APK goes into the ROM.
PACKAGES.emerald_no_partner_setup.OVERRIDES := \
    PartnerSetupPrebuilt \
    GooglePartnerSetup
endif
