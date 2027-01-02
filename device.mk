#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#
# clean-1: everything vendor-side comes from the stock 305 images (see BoardConfig.mk), so
# this file only configures the LineageOS system, system_ext, product, boot and vendor_boot.
# Product structure follows LineageOS motorola/mt6768-common and daylight/jagar.
#

# Enable project quotas and casefolding for emulated storage without sdcardfs
$(call inherit-product, $(SRC_TARGET_DIR)/product/emulated_storage.mk)

# Enforce generic ramdisk allow list
$(call inherit-product, $(SRC_TARGET_DIR)/product/generic_ramdisk.mk)

# Virtual A/B with compression (stock vendor: ro.virtual_ab.compression.enabled=true,
# userspace snapshots, xor, io_uring, batch writes, threads)
$(call inherit-product, $(SRC_TARGET_DIR)/product/virtual_ab_ota/launch_with_vendor_ramdisk.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/virtual_ab_ota/vabc_features.mk)
PRODUCT_VIRTUAL_AB_COMPRESSION_METHOD := lz4

PRODUCT_PACKAGES += \
    update_engine \
    update_engine_sideload \
    update_verifier

AB_OTA_POSTINSTALL_CONFIG += \
    RUN_POSTINSTALL_system=true \
    POSTINSTALL_PATH_system=system/bin/otapreopt_script \
    FILESYSTEM_TYPE_system=erofs \
    POSTINSTALL_OPTIONAL_system=true

PRODUCT_PACKAGES += \
    otapreopt_script

# Dynamic partitions (stock super; as LineageOS daylight/jagar)
PRODUCT_USE_DYNAMIC_PARTITIONS := true
PRODUCT_BUILD_SUPER_PARTITION := true

# API levels (stock: ro.product.first_api_level=33)
PRODUCT_SHIPPING_API_LEVEL := 33

# Boot control: stock android.hardware.boot-service.mtk in vendor; recovery needs its own
# (AOSP default, as LineageOS daylight/jagar on mt6789)
PRODUCT_PACKAGES += \
    android.hardware.boot-service.default_recovery

# Preloader partition links for OTA firmware updates (LineageOS hardware/mediatek)
PRODUCT_PACKAGES += \
    create_pl_dev \
    create_pl_dev.recovery

# Ramdisk (stock fstab, also used by first stage mount)
PRODUCT_PACKAGES += \
    fstab.mt6789

# HIDL interfaces of the aee blob (vendor/etc/init of the stock image declares them: 1.0 and 1.1).
# The module in Android.bp is build-time metadata only: prebuilt_hidl_interfaces has no install
# rules, so kati rejects the name in PRODUCT_PACKAGES ("includes non-existent modules"). The
# hidl_metadata_json singleton pulls such modules in through the reverse dependency in its
# DepsMutator, exactly as hardware/mediatek registers the stock interfaces (26.11, run 18:17).

# The vendor linker configuration of the stock image: provideLibs with liboemcrypto.so (17 bytes).
# See configs/linker.config.vendor.json for why the platform does not generate it itself.
PRODUCT_VENDOR_LINKER_CONFIG_FRAGMENTS += \
    $(LOCAL_PATH)/configs/linker.config.vendor.json

# The stock vendor.img ships MTK's own libcamera_metadata.so and our image needs it for the camera
# blobs (DT_NEEDED of libmtkcam_metadata.so, *.camera.*-impl*.so). The platform's vendor linker
# config rule lists every name of SOONG_STUB_VENDOR_LIBRARIES that exists under vendor/lib{,64};
# libcamera_metadata.so is one of them (LLNDK/VNDK stub name) and the blob shadows the stub, so it
# was added to provideLibs although the system image provides it too. linkerconfig treats that as
# fatal ("duplicate: libcamera_metadata.so is provided by default and sphal in [system]"), leaves
# /linkerconfig/ld.config.txt unwritten and keystore2 cannot start (29.11 boot, B24).
# Exclusion is a BoardConfig variable consumed by our small build/make patch.
# PRODUCT_VENDOR_LINKER_CONFIG_EXCLUDED_STUB_LIBS is not supported by EvoX.

# The three camera symlinks of the stock vendor.img whose names contain `@`: soong cannot use those
# names for a module, so extract-utils leaves them out of proprietary-files.txt and
# vendor_symlinks/Android.bp writes them by hand. A soong module nobody names in PRODUCT_PACKAGES is
# never installed - the symlinks were missing from every image of the vendor-v2 line, and without
# them the linker cannot find the camera implementations: camerahalserver fails with "library
# vendor.mediatek.hardware.camera.isphal_aidl@1.0-impl.so not found" and no camera device exists
# (task 57). The target .so files are blob copies in lib64/hw/mt6789 (MAKE_COPY_RULE_ONLY).
PRODUCT_PACKAGES += \
    vendor_camera_provider_2_6_impl \
    vendor_camera_ccap_1_0_impl \
    vendor_camera_isphal_aidl_1_0_impl

# Twelve NU6601 torch levels (50–275 mA) through the standard CameraManager API and QS dialog.
PRODUCT_PACKAGES += \
    libemerald_torch \
    camerahalserver_emerald_init

PRODUCT_COPY_FILES += \
    device/xiaomi/emerald-kernel/modules/emerald_torch/emerald_torch.ko:$(TARGET_COPY_OUT_VENDOR)/lib/modules-extra/emerald_torch.ko

# Files of the vendor partition that our tree provides instead of the stock blob (until 2.23 they were
# written into the stock image by patch-images.py; the stock copies are excluded in proprietary-files.txt).
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/configs/media/media_profiles_V1_0.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_profiles_V1_0.xml \
    $(LOCAL_PATH)/rootdir/etc/fstab.mt6789:$(TARGET_COPY_OUT_VENDOR)/etc/fstab.mt6789 \
    $(LOCAL_PATH)/rootdir/etc/ueventd.emerald.rc:$(TARGET_COPY_OUT_VENDOR)/odm/etc/ueventd.rc

# The health HAL is the MediaTek one from hardware/mediatek (our fork, aidl/health): the tree builds
# android.hardware.health-service.mediatek and a module nobody names in PRODUCT_PACKAGES is never
# installed (task B85). Until 2.23 it was a prebuilt swapped into the stock vendor.img by patch-images.py,
# which no longer applies to this line. The AOSP example HAL is not installed: it reports the Xiaomi fuel
# gauge charge counter in mAh where Android expects uAh (Settings showed 2 mAh) and the same maximum
# current on every charger (task B83). Both fixes are switched on by the ro.vendor.health.* properties
# below.
PRODUCT_PACKAGES += \
    android.hardware.health-service.mediatek

# Options of the MediaTek health HAL, read at its start (hardware/mediatek/aidl/health/Health.cpp).
# Before 2.24 patch-images.py appended them to the stock vendor build.prop; the vendor partition is
# built from the blobs now, so they belong here. All three keys are absent from the stock 305 props.
PRODUCT_VENDOR_PROPERTIES += \
    ro.vendor.health.charge_counter_in_mah=true \
    ro.vendor.health.usb_max_is_static=true \
    ro.vendor.health.state_of_health_path=/sys/class/power_supply/bms/soh

# LineageOS charging control (Settings > Battery > Charging control) needs its own HAL: the
# framework publishes the `lineagehealth` service only for the declared
# vendor.lineage.health.IChargingControl/default. The module is the LineageOS one from
# hardware/lineage/interfaces (health/aidl/default); the charge switch of this charger is configured
# in BoardConfig.mk (battery/charge_enabled, bypass mode). Until 2.23 patch-images.py copied the
# prebuilt into the stock vendor.img, which no longer applies to a vendor image built from the blobs
# (task B103). The VINTF fragment and the init file are properties of the module; the SELinux domain,
# its service_contexts and the exec label are already in the vendor policy.
PRODUCT_PACKAGES += \
    vendor.lineage.health-service.default

# Xiaomi drop recorder: citsensorservice keeps the wake-up sensor collide_detect at its maximum rate
# (100 Hz, 10 ms) all the time and records falls to /mnt/vendor/persist/sensors for after-sales
# diagnostics. It reads this property with property_get_bool at start and does not create the sensor
# when it is true (object code of the blob: the branch around the collide_detect type 33171115).
# Until 2.23 patch-images.py appended the line to the stock vendor build.prop; the vendor image is
# built from the blobs now, so it belongs here (task B103). Touch rejection (fts_ts/touchfeature),
# pickup/tilt and the other sensors are not affected: the switch gates this one sensor only.
PRODUCT_VENDOR_PROPERTIES += \
    persist.vendor.debug.collision.disable=true

PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/recovery/root/init.recovery.mt6789.rc:$(TARGET_COPY_OUT_RECOVERY)/root/init.recovery.mt6789.rc

# Allow stock vendor blobs (libwifi-hal, libwifi-system-iface) to override platform
# install rules via PRODUCT_COPY_FILES without Soong symbols/ collisions.
PRODUCT_COPY_FILES += \
    vendor/xiaomi/emerald/proprietary/vendor/lib64/libwifi-hal.so:$(TARGET_COPY_OUT_VENDOR)/lib64/libwifi-hal.so \
    vendor/xiaomi/emerald/proprietary/vendor/lib64/libwifi-system-iface.so:$(TARGET_COPY_OUT_VENDOR)/lib64/libwifi-system-iface.so

# MediaTek system-side frameworks and overlays (LineageOS hardware/mediatek)
ENABLE_VENDOR_RIL_SERVICE := true

$(call inherit-product, hardware/lineage/compat/frameworks/compat.mk)
$(call inherit-product, hardware/mediatek/frameworks/mediatek-frameworks.mk)

# Upstream LineageOS hardware/mediatek/overlay/mssi.mk calls math_gt_or_eq on
# BOARD_SHIPPING_API_LEVEL, which is empty for non-GRF devices (API 33) during
# pre-product-config. Add the mt6789 / API 33 Mssi* overlays directly without
# defining BOARD_SHIPPING_API_LEVEL or forking hardware/mediatek.
PRODUCT_PACKAGES += \
    MssiDeviceAsWebcamOverlay \
    MssiFrameworkOverlay \
    MssiFrameworkTelephonyOverlay \
    MssiNetworkStackOverlay \
    MssiTelephonyOverlay \
    MssiWifiOverlay

PRODUCT_PACKAGES_ENG += \
    MssiCarrierConfigOverlay

PRODUCT_PACKAGES += \
    MtkInCallService \
    android.hardware.vibrator-service.emerald

# MediaTek IMS (stock system_ext blobs, see proprietary-files.txt)
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/configs/permissions/privapp-permissions-com.mediatek.ims.xml:$(TARGET_COPY_OUT_SYSTEM_EXT)/etc/permissions/privapp-permissions-com.mediatek.ims.xml \
    $(LOCAL_PATH)/configs/permissions/privapp-permissions-com.mediatek.telephony.xml:$(TARGET_COPY_OUT_SYSTEM_EXT)/etc/permissions/privapp-permissions-com.mediatek.telephony.xml

# MediaTek telephony overlays that hardware/mediatek builds for vendor, copied to product (see
# overlays/*Product/Android.bp): MMTEL ImsService package, device VoLTE/VT/WFC availability.
PRODUCT_PACKAGES += \
    MssiFrameworkTelephonyOverlayProduct \
    MssiTelephonyOverlayProduct

# VoLTE/WFC on carriers whose AOSP carrier config says no (Tele2/Rostelecom 250 20 on the user's
# SIM, clean-1.1 2026-10-14: no toggle without these; with them VoLTE registered and worked). No VT
# override: the video call service is not shipped on 24.0 (see proprietary-files.txt).
PRODUCT_SYSTEM_PROPERTIES += \
    persist.dbg.volte_avail_ovr=1 \
    persist.dbg.wfc_avail_ovr=1

# Video calls (ViLTE / ViWiFi) off. The stock vendor build.prop turns them on, but the video call service
# (vtservice, media.VTS) is not shipped on 24.0. With either prop at 1, com.mediatek.ims calls
# libmtk_vt_wrapper from a NetworkCallback.onAvailable (ImsVTProviderUtil) and getVTClient waits for
# media.VTS forever, blocking the app's ConnectivityThread: no later network callback arrives, so after
# the first IMS PDN loss (LTE off/on, a short LTE drop) ImsDataSynchronizer never confirms the release to
# the modem and IMS stays unregistered until a reboot (clean-2.4 bugreports, 2026-10-19). Product props
# are loaded after vendor's and override them.
PRODUCT_PRODUCT_PROPERTIES += \
    persist.vendor.vilte_support=0 \
    persist.vendor.viwifi_support=0

# Audio: libaudiohal (AIDL) passes setParameters keys it does not know to the HAL only through an
# IHalAdapterVendorExtension service; without one they are dropped, so the stock MediaTek HAL never
# got MtkInCallService's volumeIndex (in-call volume stuck at the framework's -56 gain step at 15/15,
# clean-2.2 call log 2026-10-18). Stock HyperOS ships the same service in system_ext and sets the prop
# in system/build.prop. See audio/parameter_parser.
PRODUCT_PACKAGES += \
    android.hardware.audio.parameter_parser.service

PRODUCT_SYSTEM_PROPERTIES += \
    ro.audio.ihaladaptervendorextension_enabled=true

# Audio: the stock MediaTek "default" (primary) AIDL module does not implement
# Module::populateConnectedDevicePort, so connectExternalDevice works only with device connection
# simulation on: without it every wired headset plug failed (APM -38, tester + our phone on 2.2,
# 2026-10-18; worked again after `service call media.audio_flinger 63 i32 1`). Our frameworks/av
# (clean-2) turns simulation on for the modules listed here, right after loading them.
PRODUCT_SYSTEM_PROPERTIES += \
    ro.audio.simulate_device_connections=primary

# Enable auxiliary cameras and controls for the stock Dolby DAP effect.
PRODUCT_PACKAGES += \
    ApertureOverlayEmerald \
    XiaomiDolby

# MTP: report the phone as a mobile handset (perceived device type 3); with the default 0 Windows
# shows a generic media player icon. MtpDatabase reads it at the start of every MTP session.
PRODUCT_PRODUCT_PROPERTIES += \
    sys.usb.mtp.device_type=3

# Display
# libgui deadlocks in BLASTBufferQueue::initialize when maxAcquired + 4 > the frame event history
# size (default 8): the stock vendor's debug.sf.*duration props give maxAcquired 5 at 120 Hz, so the
# panel stayed on the lk logo (clean-1.0/1.1). 10 fixed it on the phone (2026-10-14, via the debug
# vendor_boot); see notes.md "Display root cause". The same code path is in libgui of 24.0.
PRODUCT_SYSTEM_PROPERTIES += \
    ro.lib_gui.frame_event_history_size=10

# Backlight: the stock light HAL takes a 12-bit level (color & 0xfff) only while this prop is set,
# otherwise it maps an 8-bit luma to 1..2047 in steps of ~8, and the slider jumps at the bottom
# (tester 2.16: the first 20 % = levels 9/17/25/33). frameworks/base clean-2 LightsService sends the
# 12-bit level when it is set; the scale is the full panel DBV range 1..4095 since 2.23 (was 1..2047,
# so every level below the factory maximum was half of stock). Readable only by the light HAL and
# system_server (sepolicy/private/property.te).
PRODUCT_SYSTEM_PROPERTIES += \
    ro.miui.ui.version.code=1

# Frame timestamps to MediaTek GED (frameworks/native clean-2 "libgui: Report frame timestamps to
# MediaTek GED KPI"; the stock HyperOS libgui always reports them): without them the GPU stays at
# 470-500 MHz in activity transitions, Settings 16 % janky frames -> 6 % with (jank_trans.sh, clean-2.2,
# 2026-10-18). A debug prop, so it can be switched off with adb for A/B runs.
PRODUCT_SYSTEM_PROPERTIES += \
    debug.lib_gui.mtk_ged_kpi=1

# SurfaceFlinger RenderEngine on Vulkan, as on the old r26-r30.3 and clean-1.2 trees; HWUI already
# uses Vulkan (stock vendor ro.hwui.use_vulkan=true). Runtime test on clean-2.8 (2026-10-20): with
# blur the shade janked 3.5-3.8 % instead of 4.2-4.4 % on SkiaGL and SF missed 4-11 frames instead of
# 24-30; the protected Vulkan context initializes. Nothing sets it on the stock partitions; a debug
# prop, so `setprop debug.renderengine.backend skiaglthreaded` + stop/start switches back for A/B runs.
PRODUCT_PRODUCT_PROPERTIES += \
    debug.renderengine.backend=skiavkthreaded

# Default display size 432 dpi instead of the panel's 480 (stock vendor ro.sf.lcd_density and
# TARGET_SCREEN_DENSITY): 432 is the size the user picks in Settings > Display size, and Settings
# plays the fingerprint enroll animation hint only at the default display size. Product props are
# loaded after vendor's, so this one overrides the vendor value for SurfaceFlinger and DisplayMetrics.
# Recovery gets it too through its prop.default (cosmetic: slightly smaller gaps on the install
# screen). Checked on clean-2.12 (2026-10-28): with Settings > Display size set to the default the
# hint shows, at 432 it does not.
PRODUCT_PRODUCT_PROPERTIES += \
    ro.sf.lcd_density=432

# Brightness map for the AOSP lights HAL path (stock's is for the HyperOS one); the minimum used to be
# backlight level 1 = black. Goes with the brightness range in FrameworksResOverlayEmerald.
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/configs/displayconfig/display_port_0.xml:$(TARGET_COPY_OUT_PRODUCT)/etc/displayconfig/display_port_0.xml

# Refresh rate selection as the official LineageOS xiaomi_mt6895-common (MediaTek): content detection
# and idle/touch timers 1100 ms. With the stock vendor's idle timer (600 ms) a screen that updates once a
# second (Settings > About phone, clock counters, the network traffic indicator) flips 120 -> 60 -> 120 Hz
# every second, visible as flicker: 60 mode switches in 30 s on clean-2.0. The stock vendor build.prop sets
# debug.sf.set_idle_timer_ms=600 too and SurfaceFlinger prefers it over ro.surface_flinger.set_idle_timer_ms,
# so the ro props alone changed nothing (59 switches). Product props are loaded after vendor's and override
# both. Tested on clean-2.0 through an adb overlay (2026-10-16): 0 switches in 30 s, static screen 60 Hz.
PRODUCT_PRODUCT_PROPERTIES += \
    debug.sf.set_idle_timer_ms=1100 \
    ro.surface_flinger.use_content_detection_for_refresh_rate=true \
    ro.surface_flinger.set_idle_timer_ms=1100 \
    ro.surface_flinger.set_touch_timer_ms=1100 \
    ro.surface_flinger.set_display_power_timer_ms=1000

# Honour the apps' frame rate category votes on this multi-refresh-rate (non-VRR) panel. Without it
# SurfaceFlinger drops them (LayerInfo::isVoteValidForMrr), falls back to the heuristic, and screens that
# update about once a second (Settings > About phone, YouTube portrait) stay at the max rate. The
# FlagManager sysprop override of the frame_rate_category_mrr aconfig flag, read once at SurfaceFlinger
# start. Tested on clean-2.15 through setprop + stop/start (2026-10-30): idle 60 Hz in Settings, YouTube
# feed and portrait video; 90 Hz on scroll, YouTube feed scroll and the shade; jank_trans / jank_run about
# the same as without it. About phone is 60 Hz too, but flips 60 <-> 90 Hz about once a second while the
# up-time row is on screen: it rebinds every second and AOSP boosts a view that moved (HIGH_HINT).
PRODUCT_PRODUCT_PROPERTIES += \
    debug.sf.frame_rate_category_mrr=1

# SurfaceFlinger log churn: the stock MTK mapper (mapper.mediatek.so, loaded into the surfaceflinger
# process) answers UNSUPPORTED to some buffer metadata query that SF makes on every composed frame and
# logs it as an error. It logs with the *default* liblog tag, which is the process name in lower case
# ("surfaceflinger"), while SF's own messages use "SurfaceFlinger" - so raising the minimum level for
# the lower-case tag hides the spam and keeps SF's logs. Measured on 2.18 (2026-11-06): 61,485 lines in
# 19 h, up to ~400 lines/s while scrolling, ~1-6/s on a static screen. Not the CWB/disp-dump feature:
# with persist.vendor.debug.cwb.disable=1 the dump requests stop (0) and the errors stay, so the cause
# is the per-frame metadata query, not the sensor service capture. No visual or performance effect was
# found; the cost is log churn (useful lines rotate out in 20-40 min). Verified on 2.18 through setprop
# (2026-11-06): 0 lines during a scroll burst, 12 of SF's own lines kept.
# Trade-off: error/warning lines from other vendor libs inside the surfaceflinger process that log with
# the default tag are hidden too.
PRODUCT_SYSTEM_PROPERTIES += \
    log.tag.surfaceflinger=F

# Max / min refresh rate lists in Settings > Display and the fingerprint enroll ring size
# (SettingsResOverlayEmerald).
PRODUCT_PACKAGES += \
    SettingsResOverlayEmerald

# Window and shade blur, as stock OS3.0.305.0 (its system_ext.prop sets the same prop on this vendor and
# Mali r54p1 driver). On clean-2.7 this prop was the only missing condition (SystemUI BlurUtils:
# isHighEndGfx true, disable_window_blurs 0). The off switch is AOSP's: Settings > Accessibility >
# Color and motion "Reduce blur effects" / Developer options "Allow window-level blurs".
# Not measured yet with our RenderEngine (SkiaGL): shade jank A/B with blur on/off after installing.
PRODUCT_PRODUCT_PROPERTIES += \
    ro.surface_flinger.supports_background_blur=1

# Fingerprint: the device-owned ODM ueventd configuration above supplies the
# mi_display node rule, using the base platform's existing ODM import. No custom
# system/core rule is needed. The service and geometry overlays remain below.
PRODUCT_PACKAGES += \
    EmeraldUdfps \
    FrameworksResOverlayEmerald \
    SystemUIResOverlayEmerald

# Double tap to wake: the touch gesture switch run by init for EmeraldUdfps (touch/dt2w.cpp).
PRODUCT_PACKAGES += \
    emerald_dt2w

PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/configs/keylayout/goodix_ts.kl:$(TARGET_COPY_OUT_PRODUCT)/usr/keylayout/goodix_ts.kl

# Screen-off fingerprint unlock: EmeraldUdfps's key handler in PhoneWindowManager (lineage-sdk
# config_deviceKeyHandler*). A build-time overlay, not an RRO: system_server reads lineage-sdk
# resources from the zygote's system assets, which take no RRO for lineageos.platform (an adb-installed
# RRO was ignored, 2026-10-18).
PRODUCT_PACKAGE_OVERLAYS += \
    $(LOCAL_PATH)/overlay-lineage

# Bluetooth profiles. The Bluetooth module enables a profile only when its sysprop is true
# (A2dpService.isEnabled() = isProfileA2dpSourceEnabled().orElse(false)); stock sets these in the
# HyperOS system + product build.prop, which clean-2 doesn't ship, so only GATT (BLE: the watch),
# HearingAid and SAP ran and headphones had no A2DP / HFP (clean-1.2.x and 2.0). Stock OS3.0.305.0
# set; LE Audio profiles off as on stock.
PRODUCT_PRODUCT_PROPERTIES += \
    bluetooth.profile.a2dp.source.enabled=true \
    bluetooth.profile.asha.central.enabled=true \
    bluetooth.profile.avrcp.target.enabled=true \
    bluetooth.profile.bas.client.enabled=true \
    bluetooth.profile.gatt.enabled=true \
    bluetooth.profile.hfp.ag.enabled=true \
    bluetooth.profile.hid.device.enabled=true \
    bluetooth.profile.hid.host.enabled=true \
    bluetooth.profile.map.server.enabled=true \
    bluetooth.profile.opp.enabled=true \
    bluetooth.profile.pan.nap.enabled=true \
    bluetooth.profile.pan.panu.enabled=true \
    bluetooth.profile.pbap.server.enabled=true \
    bluetooth.profile.sap.server.enabled=true \
    bluetooth.profile.bap.broadcast.assist.enabled=false \
    bluetooth.profile.bap.broadcast.source.enabled=false \
    bluetooth.profile.bap.unicast.client.enabled=false \
    bluetooth.profile.ccp.server.enabled=false \
    bluetooth.profile.csip.set_coordinator.enabled=false \
    bluetooth.profile.hap.client.enabled=false \
    bluetooth.profile.mcp.server.enabled=false \
    bluetooth.profile.vcp.controller.enabled=false

# HFP offload и LE Audio: стоковая библиотека libbluetooth_audio_session_aidl_mtk.so (в образе из
# блобов) читает пять конфигурационных файлов по жёстко прописанным plain-именам
# /vendor/etc/aidl/{hfp,le_audio}/…, а в образе с 2.23 лежат только *_mtk-копии, поэтому HFP offload
# и LE Audio не получают конфигурацию (B26, остаток B22). Файлы ставит платформа (prebuilt_etc в
# hardware/interfaces/bluetooth/audio/utils), но модулей не было в PRODUCT_PACKAGES.
# PRODUCT_COPY_FILES не годится: install-правило на каждый из пяти путей уже есть в
# out/soong/installs-lineage_emerald.mk (дубль kati).
PRODUCT_PACKAGES += \
    hfp_codec_capabilities_xml \
    aidl_audio_set_configurations_bfbs \
    aidl_audio_set_scenarios_bfbs \
    aidl_default_audio_set_configurations_json \
    aidl_default_audio_set_scenarios_json

# Log only warnings and errors from three stock components that log many lines a second at info
# and debug level: the display ambient light algorithm (libsensor-displayalgo, every light sample),
# the sensors multihal's HfLooper ("sensor N = ...") and the MediaTek hwcomposer. Tested on
# clean-2.10 (2026-10-27) with setprop: logd 2.1 -> 0.6 s CPU per minute, auto-brightness unchanged.
# For debugging: setprop log.tag.<tag> D.
PRODUCT_PRODUCT_PROPERTIES += \
    log.tag.HfLooper=W \
    log.tag.hwcomposer=W \
    log.tag.libsensor-displayalgo=W

# Point Evolution-X Updater (org.evolution.updater) at emeraldhos3/OTA
PRODUCT_PACKAGES += \
    UpdaterResOverlayEmerald

PRODUCT_SYSTEM_PROPERTIES += \
    evolution.updater.uri=https://raw.githubusercontent.com/emeraldhos3/OTA/main/builds/{device}.json

# No "Serial console" notification on userdebug: stop the console shell init.rc starts on debuggable
# builds (emerald boots with console=ttynull, the shell is attached to nothing).
PRODUCT_PACKAGES += \
    emerald_noconsole.rc

# Kernel settings that save CPU time (rootdir/etc/init/emerald_tuning.rc).
PRODUCT_PACKAGES += \
    emerald_tuning.rc

# mmd (Android memory management daemon) zram setup.
# Primary LZ4 with ZSTD recompression in RAM (zero flash wear) and a capped
# 1 GiB writeback backing device safe for 8/128 GB UFS devices.
# Requires vendor/etc/init/hw/init.mt6789.rc not to run swapon_all first.
PRODUCT_SYSTEM_PROPERTIES += \
    mmd.zram.enabled=true \
    mmd.zram.size=55% \
    mmd.zram.comp_algorithm=lz4 \
    mmd.zram.recompression.enabled=true \
    mmd.zram.recompression.algorithm=zstd \
    mmd.zram.writeback.enabled=true \
    mmd.zram.writeback.device_size=1073741824 \
    mmd.zram.writeback.limit.enabled=true \
    mmd.zram.writeback.min_free_space_mib=5120 \
    mmd.zram.writeback.max_bytes_per_day=1073741824

# Platform
TARGET_BOARD_PLATFORM := mt6789

# Soong namespaces
# hardware/google/* — ради thermal-HAL: android.hardware.thermal-service.mediatek (наш форк
# hardware/mediatek) линкует pixel-power-ext-V1-ndk (hardware/google/interfaces/power) и
# pixelatoms-cpp (hardware/google/pixel/pixelstats, вложенный soong_namespace). С 28.11 модуль в форке
# выключен (enabled: false, стоковый HAL из блобов), но его зависимости soong всё равно разрешает —
# каталоги оставлены, чтобы не проверять это часовым анализом.
PRODUCT_SOONG_NAMESPACES += \
    $(LOCAL_PATH) \
    hardware/mediatek \
    hardware/google/interfaces \
    hardware/google/pixel/pixelstats

# Pluggable Xiaomi Camera 6.8.002090.2 port (set to false to disable completely).
# Kept before emerald-vendor.mk so EIS overrides win via PRODUCT_COPY_FILES ordering.
TARGET_ENABLE_XIAOMI_CAMERA_68 ?= true
ifeq ($(TARGET_ENABLE_XIAOMI_CAMERA_68),true)
$(call inherit-product-if-exists, vendor/xiaomi/emerald-camera/camera-port-6.8.mk)
endif

# Inherit the proprietary files
$(call inherit-product, vendor/xiaomi/emerald/emerald-vendor.mk)

# GMS is inherited once by EvoX's common_full_phone.mk (WITH_GMS).
# Do not also inherit the unrelated MindTheGapps vendor/gapps package set.

# Exclude com.google.android.partnersetup from the image, including inherited GMS.
PRODUCT_PACKAGES += emerald_no_partner_setup

# The vendor partition is the stock 305 file set, built from the blobs in vendor/xiaomi/emerald, except
# for the paths the platform installs there itself (base_vendor, media_vendor, handheld_vendor: toybox
# and the shell utilities, the effect wrapper libraries (libbundlewrapper, libdownmix, libeffectproxy),
# libril, the default HALs, the vintf compatibility matrix, init and dumpsys, and the AIDL/HIDL
# interface libraries every vendor module depends on). Those paths are not shipped as blobs at all -
# `FROM_SOURCE` in vendor-blobs/list.py, 25.11: two install rules for one path is a kati error, and
# `overrides` of a phony module does not remove the platform's install rule (soong still emits it, only
# fsgen packing drops the module).
#
# The 14 sound effect implementations that the stock audio_effects_config.xml names (equalizer,
# bassboost, virtualizer, preset/environmental reverb, downmix, dynamics processing, reverb, volume,
# loudness enhancer, haptic generator, visualizer, extension) are the one exception since 03.12 (B22):
# they are blobs again, and the same-named platform modules are disabled in the forks
# (hardware/interfaces/audio/aidl/default, frameworks/av/media/libeffects). Without them the effect
# HAL could only load the Dolby DAP: the libs are dlopen'ed from the config, so the DT_NEEDED audit
# does not see them. The stock effect HAL is AIDL V3 and these blobs are built against V3, while the
# platform builds V4, whose Range added an EraserRange array - a V4 library would hand the V3 service
# a descriptor it reads with the wrong layout.

# Платформенные библиотеки, которые сток 305 содержал в разделе, а мы не просили (98 модулей,
# обоснование и правило — в самом файле).
$(call inherit-product, device/xiaomi/emerald/vendor-platform-libs.mk)

# USB rc раздела: стоковый 305 `/etc/init/hw/init.mt6789.usb.rc` — 51 955 Б (1051 строка) с полной
# настройкой configfs-гаджета (ncm, rndis, uvc, mass_storage, adb/mtp/ptp и привязка UDC). Пакетный
# `hardware/mediatek/aidl/gadget` — урезанный вариант (30 566 Б); с ним гаджет не конфигурируется и ПК
# не видит телефон (найдено 28.11, B22). Стоковый файл снова блоб (`list.py`: путь убран из FROM_SOURCE).
# Штатный soong-переключатель выключает пакетный модуль только для этого устройства, иначе его правило
# установки осталось бы и дало с копией блоба дубль kati.
$(call soong_config_set,mediatek_gadget,use_custom_usb_gadget_rc,true)

# Объявления USB host/accessory: платформенные prebuilt-модули (frameworks/native/data/etc) ставят те же
# файлы, что были в стоковом vendor, — побайтово (845 и 868 Б), поэтому блобы не нужны.
PRODUCT_PACKAGES += \
    android.hardware.usb.accessory.prebuilt.xml \
    android.hardware.usb.host.prebuilt.xml

# Объявления возможностей (frameworks/native/data/etc): сток 305 держал их в /vendor/etc/permissions,
# а платформа их сама не ставит — собранный из блобов vendor вышел без них (03.12). Цена: без
# android.hardware.telephony.ims PhoneFactory не создаёт ImsResolver вовсе ("IMS is not supported on
# this device, skipping ImsResolver") — VoLTE не регистрируется и звонки идут только через CS/2G;
# без android.hardware.bluetooth_le, software.verified_boot и device_id_attestation приложения не
# видят BLE, подтверждения загрузки и аттестации. Модули soc_specific: ставятся теми же именами
# *.prebuilt.xml в /vendor/etc/permissions и побайтово равны стоку (как USB выше).
# android.hardware.hardware_keystore.xml сюда не входит: модуль объявляет KeyMint 500, а сток 305 и
# наш HAL (mitee) — 400, поэтому стоковый файл кладётся копией ниже.
PRODUCT_PACKAGES += \
    android.hardware.audio.low_latency.prebuilt.xml \
    android.hardware.bluetooth_le.prebuilt.xml \
    android.hardware.consumerir.prebuilt.xml \
    android.hardware.faketouch.prebuilt.xml \
    android.hardware.location.gps.prebuilt.xml \
    android.hardware.sensor.accelerometer.prebuilt.xml \
    android.hardware.sensor.compass.prebuilt.xml \
    android.hardware.sensor.gyroscope.prebuilt.xml \
    android.hardware.sensor.light.prebuilt.xml \
    android.hardware.sensor.proximity.prebuilt.xml \
    android.hardware.sensor.stepcounter.prebuilt.xml \
    android.hardware.sensor.stepdetector.prebuilt.xml \
    android.hardware.telephony.ims.prebuilt.xml \
    android.hardware.touchscreen.multitouch.distinct.prebuilt.xml \
    android.hardware.vulkan.compute-0.prebuilt.xml \
    android.hardware.vulkan.level-1.prebuilt.xml \
    android.hardware.vulkan.version-1_3.prebuilt.xml \
    android.hardware.wifi.passpoint.prebuilt.xml \
    android.software.device_id_attestation.prebuilt.xml \
    android.software.ipsec_tunnels.prebuilt.xml \
    android.software.verified_boot.prebuilt.xml \
    features_com.android.virt.xml \
    handheld_core_hardware.prebuilt.xml

# Key attestation: сток 305 объявляет android.hardware.hardware_keystore version=400 (KeyMint у нас
# V4, mitee), а платформенный модуль android.hardware.hardware_keystore.xml ставит 500 — его не берём.
# Стоковый файл кладём копией под своим именем: SystemConfig читает все *.xml в /etc/permissions,
# имя файла для объявления возможностей не важно. Путь модуля (без _v400) не трогаем, чтобы не было
# дубля правила.
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/configs/permissions/android.hardware.hardware_keystore_v400.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.hardware_keystore_v400.xml

# VINTF-фрагмент AIDL BluetoothAudio HAL (android.hardware.bluetooth.audio V5): без него servicemanager
# отвергает регистрацию IBluetoothAudioProviderFactory с -3 (VINTF declaration error), ModuleBluetooth
# пишет "Failed to create bluetooth audio provider factory", наушники подключаются, но звука нет
# (проверено на телефоне 03.12: с файлом сервис появляется). Провайдер даёт стоковый MTK audio HAL
# (android.hardware.bluetooth.audio-impl-mediatek); платформенный модуль объявил бы V6.
# Имя файла — bluetooth_audio_mtk.xml, а не стоковое: на путь .../bluetooth_audio.xml у платформы есть
# безусловное правило copy-vintf-manifest-checked от android.hardware.bluetooth.audio-impl (он в
# PRODUCT_PACKAGES не входит, но правило есть) — одноимённый PRODUCT_COPY_FILES дал бы дубль kati.
# assemble_vintf читает все *.xml каталога, имя не важно; содержимое побайтово стоковое (370 Б).
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/configs/vintf/bluetooth_audio_mtk.xml:$(TARGET_COPY_OUT_VENDOR)/etc/vintf/manifest/bluetooth_audio_mtk.xml

# `vendor.usb.controller` стоковый rc выставляет сам (post-fs); здесь то же значение и раньше — так
# было и до task 54, менять не стали (ранняя установка тому же значению не мешает).
PRODUCT_VENDOR_PROPERTIES += vendor.usb.controller=musb-hdrc

# VINTF-фрагмент hostapd: платформенный модуль external/wpa_supplicant_8/hostapd собирает тот же
# фрагмент, что был в стоке (304 Б). Без него объявленный IHostapd/default не имеет записи в манифесте.
PRODUCT_PACKAGES += \
    android.hardware.wifi.hostapd.xml

# Static RROs of the stock vendor partition (modules in prebuilts/overlays/Android.bp: a prebuilt APK
# cannot be a copy rule and android_app_import cannot install into /vendor/overlay).
PRODUCT_PACKAGES += \
    emerald_overlay_CellbroadcastUIResOverlay \
    emerald_overlay_FrameworkResOverlay \
    emerald_overlay_FrameworkResOverlayExt \
    emerald_overlay_MtkSettingsResOverlay \
    emerald_overlay_MtkTelephonyServiceResOverlay \
    emerald_overlay_SettingsProviderResOverlay \
    emerald_overlay_WifiResMainlineOverlay \
    emerald_overlay_WifiResOverlay

# The vendor partition gets its policy from the platform build: the MediaTek source policy
# (device/mediatek/sepolicy_vndr, included in BoardConfig.mk) plus our own vendor dir
# (device/xiaomi/emerald/sepolicy/vendor) with file_contexts for the stock blobs. The stock
# /vendor/etc/selinux files are not shipped: the platform's install rules own those paths.

# Задача 55: стоковый android.hardware.wifi-V3-ndk.so (AIDL V3, нужен MTK-HAL из блобов) ставим
# в /vendor/lib64/hw, а не в /vendor/lib64: штатный путь занимает правило aidl_interface, у которого
# нет per-version «enabled: false», а /vendor/lib64/hw — тоже search path vendor-неймспейса и правил
# платформы на него нет. Сам файл лежит в блоб-репозитории (list.py: V3-ndk в FROM_SOURCE).
PRODUCT_COPY_FILES += \
    vendor/xiaomi/emerald/proprietary/vendor/lib64/android.hardware.wifi-V3-ndk.so:$(TARGET_COPY_OUT_VENDOR)/lib64/hw/android.hardware.wifi-V3-ndk.so \
    vendor/xiaomi/emerald/proprietary/vendor/lib64/android.hardware.camera.common-V2-ndk.so:$(TARGET_COPY_OUT_VENDOR)/lib64/hw/android.hardware.camera.common-V2-ndk.so

# No generic ramdisk is passed from boot by this bootloader. The vendor debug
# image follows vendor_boot; a boot-debug image would reintroduce a boot ramdisk.
PRODUCT_BUILD_DEBUG_BOOT_IMAGE := false

# Stub out Xiaomi Play Auto Installs (android.autoinstalls.config.Xiaomi.model)
PRODUCT_PACKAGES += \
    XiaomiPaiStubEmerald

# first-stage init tolerates an unformatted, formattable /metadata. The fs action
# in stock init.mt6789.rc runs mount_all --early; fs_mgr formats it in SECOND stage
# before late-fs/vold. Do not format metadata unconditionally in an init script.
PRODUCT_PACKAGES += \
    mke2fs \
    e2fsdroid

# Legacy vendor ABI: only audited consumers gain these DT_NEEDED entries during
# extraction. Standard libcrypto/libaudioutils stay built from platform sources.
PRODUCT_PACKAGES += \
    libaudioutils_shim \
    libemerald_crypto_compat

# Device-owned Android 17 service credentials/capabilities (no stock rc duplicate).
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/rootdir/etc/init/android.hardware.wifi.supplicant-service.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/android.hardware.wifi.supplicant-service.rc

# Keep the temporary early-boot logger across source builds while bring-up is
# active. Its explicit su domain is available only in userdebug/eng builds.
PRODUCT_PACKAGES_DEBUG += \
    emerald_bootlog

# Android Virtualization Framework (AVF) + Linux Terminal (GenieZone /dev/gzvm).
# VmTerminalApp and vmnic are bundled inside com.android.virt when PRODUCT_AVF_ENABLED=true
# (cp2a inherits RELEASE_AVF_SUPPORT_CUSTOM_VM_WITH_PARAVIRTUALIZED_DEVICES=true and
# RELEASE_AVF_ENABLE_NETWORK=true from bp1a).
PRODUCT_AVF_ENABLED := true
PRODUCT_AVF_REMOTE_ATTESTATION_DISABLED := true
