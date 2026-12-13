/*
 * Copyright (C) 2026 The LineageOS Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */

#include <aidl/android/hardware/vibrator/BnVibrator.h>
#include <android/binder_manager.h>
#include <android/binder_process.h>
#include <android/log.h>
#include <fcntl.h>
#include <linux/input.h>
#include <sys/ioctl.h>
#include <unistd.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cstdint>
#include <cstring>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#define LOG_TAG "android.hardware.vibrator-service.emerald"
#define ALOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define ALOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

using aidl::android::hardware::vibrator::BnVibrator;
using aidl::android::hardware::vibrator::CompositeEffect;
using aidl::android::hardware::vibrator::CompositePrimitive;
using aidl::android::hardware::vibrator::Effect;
using aidl::android::hardware::vibrator::EffectStrength;
using aidl::android::hardware::vibrator::IVibratorCallback;

namespace {

/**
 * Finds and opens the awinic_haptic force-feedback input event device.
 */
int openAwinicInputDevice() {
    for (int i = 0; i < 32; ++i) {
        std::string path = "/dev/input/event" + std::to_string(i);
        int fd = open(path.c_str(), O_RDWR | O_CLOEXEC);
        if (fd < 0) continue;
        char name[128] = {};
        if (ioctl(fd, EVIOCGNAME(sizeof(name) - 1), name) >= 0) {
            if (std::strstr(name, "awinic_haptic") != nullptr) {
                ALOGI("Opened %s (%s)", path.c_str(), name);
                return fd;
            }
        }
        close(fd);
    }
    ALOGE("Failed to find awinic_haptic input device");
    return -1;
}

float strengthToAmplitude(EffectStrength strength) {
    switch (strength) {
        case EffectStrength::LIGHT:
            return 0.35f;
        case EffectStrength::MEDIUM:
            return 0.65f;
        case EffectStrength::STRONG:
            return 1.0f;
        default:
            return 0.65f;
    }
}

int16_t effectToHwId(Effect effect) {
    switch (effect) {
        case Effect::CLICK:
            return 0;
        case Effect::DOUBLE_CLICK:
            return 1;
        case Effect::TICK:
            return 2;
        case Effect::THUD:
            return 3;
        case Effect::POP:
            return 4;
        case Effect::HEAVY_CLICK:
            return 5;
        case Effect::TEXTURE_TICK:
            return 2;
        default:
            return -1;
    }
}

int32_t effectDurationMs(Effect effect) {
    switch (effect) {
        case Effect::CLICK:
            return 20;
        case Effect::DOUBLE_CLICK:
            return 80;
        case Effect::TICK:
            return 15;
        case Effect::THUD:
            return 25;
        case Effect::POP:
            return 20;
        case Effect::HEAVY_CLICK:
            return 30;
        case Effect::TEXTURE_TICK:
            return 15;
        default:
            return -1;
    }
}

int16_t primitiveToHwId(CompositePrimitive primitive) {
    switch (primitive) {
        case CompositePrimitive::CLICK:
            return 0;
        case CompositePrimitive::THUD:
            return 3;
        case CompositePrimitive::SPIN:
            return 4;
        case CompositePrimitive::QUICK_RISE:
            return 4;
        case CompositePrimitive::SLOW_RISE:
            return 5;
        case CompositePrimitive::QUICK_FALL:
            return 2;
        case CompositePrimitive::LOW_TICK:
            return 2;
        default:
            return -1;
    }
}

int32_t primitiveDurationMs(CompositePrimitive primitive) {
    switch (primitive) {
        case CompositePrimitive::CLICK:
            return 20;
        case CompositePrimitive::THUD:
            return 25;
        case CompositePrimitive::SPIN:
            return 20;
        case CompositePrimitive::QUICK_RISE:
            return 20;
        case CompositePrimitive::SLOW_RISE:
            return 30;
        case CompositePrimitive::QUICK_FALL:
            return 15;
        case CompositePrimitive::LOW_TICK:
            return 15;
        default:
            return -1;
    }
}

/**
 * AIDL IVibrator/default implementation for Xiaomi emerald (awinic_haptic).
 * Uses FF_PERIODIC + FF_CUSTOM for hardware RAM/RTP effects and primitives,
 * and FF_CONSTANT for arbitrary duration oneshot vibrations.
 */
class EmeraldVibrator : public BnVibrator {
  public:
    EmeraldVibrator() : mFd(openAwinicInputDevice()) {}
    ~EmeraldVibrator() override {
        if (mFd >= 0) close(mFd);
    }

    ndk::ScopedAStatus getCapabilities(int32_t* _aidl_return) override {
        *_aidl_return = static_cast<int32_t>(IVibrator::CAP_ON_CALLBACK) |
                        static_cast<int32_t>(IVibrator::CAP_PERFORM_CALLBACK) |
                        static_cast<int32_t>(IVibrator::CAP_AMPLITUDE_CONTROL) |
                        static_cast<int32_t>(IVibrator::CAP_COMPOSE_EFFECTS);
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus off() override {
        mGen.fetch_add(1, std::memory_order_relaxed);
        std::lock_guard<std::mutex> lock(mLock);
        stopLocked();
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus on(int32_t timeoutMs,
                          const std::shared_ptr<IVibratorCallback>& callback) override {
        if (timeoutMs <= 0) {
            return ndk::ScopedAStatus::fromExceptionCode(EX_ILLEGAL_ARGUMENT);
        }
        uint64_t gen = mGen.fetch_add(1, std::memory_order_relaxed) + 1;
        {
            std::lock_guard<std::mutex> lock(mLock);
            if (!playConstantLocked(timeoutMs, mAmplitude)) {
                return ndk::ScopedAStatus::fromExceptionCode(EX_ILLEGAL_STATE);
            }
        }
        if (callback) {
            std::thread([this, timeoutMs, callback, gen]() {
                std::this_thread::sleep_for(std::chrono::milliseconds(timeoutMs));
                if (mGen.load(std::memory_order_relaxed) == gen) {
                    std::lock_guard<std::mutex> lock(mLock);
                    if (mGen.load(std::memory_order_relaxed) == gen) stopLocked();
                }
                callback->onComplete();
            }).detach();
        }
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus perform(Effect effect, EffectStrength strength,
                               const std::shared_ptr<IVibratorCallback>& callback,
                               int32_t* _aidl_return) override {
        int16_t hwId = effectToHwId(effect);
        int32_t dur = effectDurationMs(effect);
        if (hwId < 0 || dur < 0) {
            return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
        }
        float amp = strengthToAmplitude(strength);
        uint64_t gen = mGen.fetch_add(1, std::memory_order_relaxed) + 1;
        int32_t actualDur = dur;
        {
            std::lock_guard<std::mutex> lock(mLock);
            if (!playPeriodicLocked(hwId, dur, amp, &actualDur)) {
                return ndk::ScopedAStatus::fromExceptionCode(EX_ILLEGAL_STATE);
            }
        }
        if (callback) {
            std::thread([this, actualDur, callback, gen]() {
                std::this_thread::sleep_for(std::chrono::milliseconds(actualDur));
                if (mGen.load(std::memory_order_relaxed) == gen) {
                    std::lock_guard<std::mutex> lock(mLock);
                    if (mGen.load(std::memory_order_relaxed) == gen) stopLocked();
                }
                callback->onComplete();
            }).detach();
        }
        *_aidl_return = actualDur;
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus getSupportedEffects(std::vector<Effect>* _aidl_return) override {
        *_aidl_return = {
            Effect::CLICK,
            Effect::DOUBLE_CLICK,
            Effect::TICK,
            Effect::THUD,
            Effect::POP,
            Effect::HEAVY_CLICK,
            Effect::TEXTURE_TICK,
        };
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus setAmplitude(float amplitude) override {
        if (amplitude <= 0.0f || amplitude > 1.0f) {
            return ndk::ScopedAStatus::fromExceptionCode(EX_ILLEGAL_ARGUMENT);
        }
        std::lock_guard<std::mutex> lock(mLock);
        mAmplitude = amplitude;
        setGainLocked(amplitude);
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus setExternalControl(bool enabled) override {
        (void)enabled;
        return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
    }

    ndk::ScopedAStatus getCompositionDelayMax(int32_t* _aidl_return) override {
        *_aidl_return = 1000;
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus getCompositionSizeMax(int32_t* _aidl_return) override {
        *_aidl_return = 128;
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus getSupportedPrimitives(
        std::vector<CompositePrimitive>* _aidl_return) override {
        *_aidl_return = {
            CompositePrimitive::CLICK,
            CompositePrimitive::THUD,
            CompositePrimitive::SPIN,
            CompositePrimitive::QUICK_RISE,
            CompositePrimitive::SLOW_RISE,
            CompositePrimitive::QUICK_FALL,
            CompositePrimitive::LOW_TICK,
        };
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus getPrimitiveDuration(CompositePrimitive primitive,
                                            int32_t* _aidl_return) override {
        int32_t dur = primitiveDurationMs(primitive);
        if (dur < 0) {
            return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
        }
        *_aidl_return = dur;
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus getResonantFrequency(float* /*_aidl_return*/) override {
        return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
    }

    ndk::ScopedAStatus getQFactor(float* /*_aidl_return*/) override {
        return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
    }

    ndk::ScopedAStatus getFrequencyResolution(float* /*_aidl_return*/) override {
        return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
    }

    ndk::ScopedAStatus getFrequencyMinimum(float* /*_aidl_return*/) override {
        return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
    }

    ndk::ScopedAStatus getBandwidthAmplitudeMap(std::vector<float>* /*_aidl_return*/) override {
        return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
    }

    ndk::ScopedAStatus getPwlePrimitiveDurationMax(int32_t* /*_aidl_return*/) override {
        return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
    }

    ndk::ScopedAStatus getPwleCompositionSizeMax(int32_t* /*_aidl_return*/) override {
        return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
    }

    ndk::ScopedAStatus getSupportedBraking(
            std::vector<::aidl::android::hardware::vibrator::Braking>* /*_aidl_return*/) override {
        return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
    }

    ndk::ScopedAStatus composePwle(
            const std::vector<::aidl::android::hardware::vibrator::PrimitivePwle>& /*composite*/,
            const std::shared_ptr<IVibratorCallback>& /*callback*/) override {
        return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
    }

    ndk::ScopedAStatus compose(const std::vector<CompositeEffect>& composite,
                               const std::shared_ptr<IVibratorCallback>& callback) override {
        if (composite.empty() || composite.size() > 128) {
            return ndk::ScopedAStatus::fromExceptionCode(EX_ILLEGAL_ARGUMENT);
        }
        for (const auto& item : composite) {
            if (item.delayMs < 0 || item.delayMs > 1000 ||
                item.scale < 0.0f || item.scale > 1.0f ||
                primitiveToHwId(item.primitive) < 0) {
                return ndk::ScopedAStatus::fromExceptionCode(EX_ILLEGAL_ARGUMENT);
            }
        }

        uint64_t gen = mGen.fetch_add(1, std::memory_order_relaxed) + 1;
        std::thread([this, composite, callback, gen]() {
            for (const auto& item : composite) {
                if (mGen.load(std::memory_order_relaxed) != gen) break;
                if (item.delayMs > 0) {
                    std::this_thread::sleep_for(std::chrono::milliseconds(item.delayMs));
                }
                if (mGen.load(std::memory_order_relaxed) != gen) break;
                int16_t hwId = primitiveToHwId(item.primitive);
                int32_t dur = primitiveDurationMs(item.primitive);
                int32_t actualDur = dur;
                float amp = std::max(item.scale, 0.20f);
                {
                    std::lock_guard<std::mutex> lock(mLock);
                    if (mGen.load(std::memory_order_relaxed) != gen) break;
                    playPeriodicLocked(hwId, dur, amp, &actualDur);
                }
                std::this_thread::sleep_for(std::chrono::milliseconds(actualDur));
            }
            if (mGen.load(std::memory_order_relaxed) == gen) {
                std::lock_guard<std::mutex> lock(mLock);
                if (mGen.load(std::memory_order_relaxed) == gen) stopLocked();
            }
            if (callback) callback->onComplete();
        }).detach();

        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus getSupportedAlwaysOnEffects(std::vector<Effect>* _aidl_return) override {
        (void)_aidl_return;
        return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
    }

    ndk::ScopedAStatus alwaysOnEnable(int32_t id, Effect effect, EffectStrength strength) override {
        (void)id;
        (void)effect;
        (void)strength;
        return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
    }

    ndk::ScopedAStatus alwaysOnDisable(int32_t id) override {
        (void)id;
        return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
    }

  private:
    void setGainLocked(float amplitude) {
        if (mFd < 0) return;
        float clamped = std::clamp(amplitude, 0.05f, 1.0f);
        struct input_event gain {};
        gain.type = EV_FF;
        gain.code = FF_GAIN;
        gain.value = static_cast<int32_t>(clamped * 0xFFFF);
        write(mFd, &gain, sizeof(gain));
    }

    void stopLocked() {
        if (mFd < 0 || mEffectId < 0) return;
        struct input_event stop {};
        stop.type = EV_FF;
        stop.code = static_cast<uint16_t>(mEffectId);
        stop.value = 0;
        write(mFd, &stop, sizeof(stop));
        ioctl(mFd, EVIOCRMFF, mEffectId);
        mEffectId = -1;
    }

    bool playPeriodicLocked(int16_t hwEffectId, int32_t fallbackMs, float amplitude, int32_t* outMs) {
        if (mFd < 0) {
            mFd = openAwinicInputDevice();
            if (mFd < 0) return false;
        }
        stopLocked();
        setGainLocked(amplitude);

        float clamped = std::clamp(amplitude, 0.05f, 1.0f);
        int16_t data[6] = {hwEffectId, 0, 0, 0, 0, 0};
        struct ff_effect effect {};
        effect.type = FF_PERIODIC;
        effect.id = -1;
        effect.replay.length = 0;
        effect.replay.delay = 0;
        effect.u.periodic.waveform = FF_CUSTOM;
        effect.u.periodic.magnitude = static_cast<int16_t>(clamped * 0x7FFF);
        effect.u.periodic.custom_len = 6;
        effect.u.periodic.custom_data = data;

        if (ioctl(mFd, EVIOCSFF, &effect) < 0) {
            ALOGE("FF_PERIODIC EVIOCSFF failed (id=%d): %s, falling back to FF_CONSTANT",
                  hwEffectId, std::strerror(errno));
            *outMs = fallbackMs;
            return playConstantLocked(fallbackMs, amplitude);
        }
        setGainLocked(clamped);
        mEffectId = effect.id;
        *outMs = (data[1] > 0) ? data[1] : fallbackMs;

        struct input_event play {};
        play.type = EV_FF;
        play.code = static_cast<uint16_t>(mEffectId);
        play.value = 1;
        if (write(mFd, &play, sizeof(play)) < 0) {
            ALOGE("write EV_FF play failed: %s", std::strerror(errno));
            return false;
        }
        return true;
    }

    bool playConstantLocked(int32_t durationMs, float amplitude) {
        if (mFd < 0) {
            mFd = openAwinicInputDevice();
            if (mFd < 0) return false;
        }
        stopLocked();
        setGainLocked(amplitude);

        struct ff_effect effect {};
        effect.type = FF_CONSTANT;
        effect.id = -1;
        effect.replay.length = static_cast<uint16_t>(std::clamp(durationMs, 1, 65535));
        effect.replay.delay = 0;
        effect.u.constant.level = 0x7FFF;

        if (ioctl(mFd, EVIOCSFF, &effect) < 0) {
            ALOGE("FF_CONSTANT EVIOCSFF failed: %s", std::strerror(errno));
            return false;
        }
        mEffectId = effect.id;

        struct input_event play {};
        play.type = EV_FF;
        play.code = static_cast<uint16_t>(mEffectId);
        play.value = 1;
        if (write(mFd, &play, sizeof(play)) < 0) {
            ALOGE("write EV_FF play failed: %s", std::strerror(errno));
            return false;
        }
        return true;
    }

    int mFd = -1;
    int mEffectId = -1;
    float mAmplitude = 1.0f;
    std::mutex mLock;
    std::atomic<uint64_t> mGen{0};
};

}  // namespace

int main() {
    ABinderProcess_setThreadPoolMaxThreadCount(0);
    std::shared_ptr<EmeraldVibrator> vib = ndk::SharedRefBase::make<EmeraldVibrator>();
    const std::string instance = std::string(EmeraldVibrator::descriptor) + "/default";
    binder_status_t status = AServiceManager_addService(vib->asBinder().get(), instance.c_str());
    if (status != STATUS_OK) {
        ALOGE("Failed to register %s: %d", instance.c_str(), status);
        return 1;
    }
    ALOGI("Registered %s", instance.c_str());
    ABinderProcess_joinThreadPool();
    return 0;
}
