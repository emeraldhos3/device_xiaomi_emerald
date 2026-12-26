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
#include <unistd.h>

#include <algorithm>
#include <atomic>
#include <condition_variable>
#include <cmath>
#include <optional>
#include <chrono>
#include <cstdint>
#include <cstring>
#include <cstdlib>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include "Haptics.h"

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

struct HapticNodes {
    const char* name;
    const char* gainPath;
    const char* compensationPath;
    const char* sequencePath;
    const char* loopPath;
    const char* brightnessPath;
};

constexpr char kVoltagePath[] = "/sys/class/power_supply/battery/voltage_now";

constexpr HapticNodes kAwinicNodes = {
    "aw8622x (6-005a)",
    "/sys/bus/i2c/devices/6-005a/gain",
    "/sys/bus/i2c/devices/6-005a/ram_vbat_comp",
    "/sys/bus/i2c/devices/6-005a/seq",
    "/sys/bus/i2c/devices/6-005a/loop",
    "/sys/bus/i2c/devices/6-005a/leds/awinic_vibrator/brightness",
};

constexpr HapticNodes kFoursemiNodes = {
    "fs3001 (6-0034)",
    "/sys/bus/i2c/devices/6-0034/gain",
    "/sys/bus/i2c/devices/6-0034/vbat_mode",
    "/sys/bus/i2c/devices/6-0034/seq",
    "/sys/bus/i2c/devices/6-0034/loop",
    "/sys/bus/i2c/devices/6-0034/leds/foursemi_vibrator/brightness",
};

bool allWritable(const HapticNodes& nodes, const char** missingPath = nullptr) {
    for (const char* path : {nodes.gainPath, nodes.compensationPath, nodes.sequencePath,
                             nodes.loopPath, nodes.brightnessPath}) {
        if (access(path, W_OK) != 0) {
            if (missingPath != nullptr) *missingPath = path;
            return false;
        }
    }
    return true;
}

enum class Envelope {
    NONE,
    SPIN,
    QUICK_RISE,
    SLOW_RISE,
    QUICK_FALL,
};

struct Pulse {
    int16_t waveId;
    int32_t durationMs;
    float amplitude;
    Envelope envelope = Envelope::NONE;
};

// Use original RAM waves 1 (click), 7 (thud), 8 (light tick), and 9 (low tick).
// Their waveforms include the original drive/braking shape. LED brightness
// starts them synchronously and restores the driver's saved F0 trim, while
// gain_store accepts the complete 0..128 amplitude range.
// Continuous primitives (SPIN/QUICK_RISE/SLOW_RISE/QUICK_FALL) modulate gain
// over the original looping wave 11 with cancellable envelope steps.
// Every profile uses the full nominal gain at scale=1. Distinctions come from
// the stock waveform/envelope, not hidden per-effect attenuation.
std::optional<Pulse> primitivePulse(CompositePrimitive primitive) {
    switch (primitive) {
        case CompositePrimitive::NOOP:       return Pulse{0, 0, 0.0f, Envelope::NONE};
        case CompositePrimitive::CLICK:      return Pulse{1, 20, 1.0f, Envelope::NONE};
        case CompositePrimitive::THUD:       return Pulse{7, 30, 1.0f, Envelope::NONE};
        case CompositePrimitive::SPIN:       return Pulse{11, 120, 1.0f, Envelope::SPIN};
        case CompositePrimitive::QUICK_RISE: return Pulse{11, 150, 1.0f, Envelope::QUICK_RISE};
        case CompositePrimitive::SLOW_RISE:  return Pulse{11, 500, 1.0f, Envelope::SLOW_RISE};
        case CompositePrimitive::QUICK_FALL: return Pulse{11, 100, 1.0f, Envelope::QUICK_FALL};
        case CompositePrimitive::LIGHT_TICK: return Pulse{8, 15, 1.0f, Envelope::NONE};
        case CompositePrimitive::LOW_TICK:   return Pulse{9, 15, 1.0f, Envelope::NONE};
        default:                            return std::nullopt;
    }
}

float envelopeFactor(Envelope envelope, float t) {
    t = std::clamp(t, 0.0f, 1.0f);
    switch (envelope) {
        case Envelope::QUICK_RISE:
            return 0.10f + 0.90f * (t * t);
        case Envelope::SLOW_RISE:
            return 0.05f + 0.95f * (t * t);
        case Envelope::QUICK_FALL: {
            const float r = 1.0f - t;
            return std::max(0.05f, r * r);
        }
        case Envelope::SPIN:
            return 0.55f + 0.45f * std::sin(2.0f * 3.14159265f * 3.0f * t);
        case Envelope::NONE:
        default:
            return 1.0f;
    }
}

int32_t envelopeStepMs(Envelope envelope) {
    switch (envelope) {
        case Envelope::SLOW_RISE: return 20;
        default:                  return 10;
    }
}

std::optional<Pulse> effectPulse(Effect effect) {
    switch (effect) {
        case Effect::CLICK:        return Pulse{1, 20, 1.0f};
        case Effect::DOUBLE_CLICK: return Pulse{1, 20, 1.0f};
        case Effect::HEAVY_CLICK:  return Pulse{1, 30, 1.0f};
        case Effect::TICK:         return Pulse{8, 15, 1.0f};
        case Effect::TEXTURE_TICK: return Pulse{9, 15, 1.0f};
        default:                  return std::nullopt;
    }
}

float strengthAmplitude(EffectStrength strength) {
    switch (strength) {
        case EffectStrength::LIGHT:  return 0.35f;
        case EffectStrength::MEDIUM: return 0.65f;
        case EffectStrength::STRONG: return 1.0f;
        default:                    return -1.0f;
    }
}

bool writeText(const char* path, const std::string& text) {
    int fd = open(path, O_WRONLY | O_CLOEXEC);
    if (fd < 0) return false;
    const bool success = write(fd, text.data(), text.size()) == static_cast<ssize_t>(text.size());
    close(fd);
    return success;
}

bool writeValue(const char* path, int value) {
    return writeText(path, std::to_string(value));
}

// A single cancellable worker owns timing. Replacing a request wakes it
// immediately; no detached sleepers or stale callbacks can stop a newer effect.
class EmeraldVibrator : public BnVibrator {
  public:
    EmeraldVibrator() : mWorker(&EmeraldVibrator::run, this),
                        mVoltageWorker(&EmeraldVibrator::monitorVoltage, this) {}
    ~EmeraldVibrator() override {
        {
            std::lock_guard<std::mutex> lock(mLock);
            mExit = true;
            cancelLocked();
        }
        mCondition.notify_all();
        mWorker.join();
        mVoltageWorker.join();
    }

    ndk::ScopedAStatus getCapabilities(int32_t* result) override {
        *result = IVibrator::CAP_ON_CALLBACK | IVibrator::CAP_PERFORM_CALLBACK |
                  IVibrator::CAP_AMPLITUDE_CONTROL | IVibrator::CAP_COMPOSE_EFFECTS;
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus off() override {
        std::lock_guard<std::mutex> lock(mLock);
        cancelLocked();
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus on(int32_t timeoutMs,
                         const std::shared_ptr<IVibratorCallback>& callback) override {
        if (timeoutMs <= 0) return illegalArgument();
        std::lock_guard<std::mutex> lock(mLock);
        if (!readyLocked()) return illegalState();
        cancelLocked();
        mConstant = true;
        // on() must start before returning: the framework sets the amplitude
        // immediately afterwards. setAmplitude() updates this active waveform.
        if (!playConstantLocked(timeoutMs)) return illegalState();
        mPending = Work{{}, callback, timeoutMs};
        mCondition.notify_all();
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus perform(Effect effect, EffectStrength strength,
                              const std::shared_ptr<IVibratorCallback>& callback,
                              int32_t* result) override {
        auto pulse = effectPulse(effect);
        if (!pulse) return unsupported();
        const float amplitude = strengthAmplitude(strength);
        if (amplitude < 0) return illegalArgument();
        pulse->amplitude *= amplitude;
        std::lock_guard<std::mutex> lock(mLock);
        if (!readyLocked()) return illegalState();
        cancelLocked();
        int duration;
        if (!playPulseLocked(*pulse, &duration)) return illegalState();
        Work work{{Step{*pulse, 0, duration, true}}, callback, 0};
        *result = duration;
        if (effect == Effect::DOUBLE_CLICK) {
            work.steps.push_back(Step{*pulse, 52, pulse->durationMs, false});
            *result += 52 + pulse->durationMs;
        }
        mPending = std::move(work);
        mCondition.notify_all();
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus getSupportedEffects(std::vector<Effect>* result) override {
        *result = {Effect::CLICK, Effect::DOUBLE_CLICK, Effect::TICK,
                   Effect::HEAVY_CLICK, Effect::TEXTURE_TICK};
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus setAmplitude(float amplitude) override {
        if (!emerald::haptics::validScale(amplitude) || amplitude == 0) return illegalArgument();
        std::lock_guard<std::mutex> lock(mLock);
        mAmplitude = amplitude;
        if (mConstant && !setGainLocked(amplitude)) return illegalState();
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus setExternalControl(bool) override { return unsupported(); }
    ndk::ScopedAStatus getCompositionDelayMax(int32_t* result) override {
        *result = 1000;
        return ndk::ScopedAStatus::ok();
    }
    ndk::ScopedAStatus getCompositionSizeMax(int32_t* result) override {
        *result = 128;
        return ndk::ScopedAStatus::ok();
    }
    ndk::ScopedAStatus getSupportedPrimitives(std::vector<CompositePrimitive>* result) override {
        *result = {CompositePrimitive::NOOP, CompositePrimitive::CLICK,
                   CompositePrimitive::THUD, CompositePrimitive::SPIN,
                   CompositePrimitive::QUICK_RISE, CompositePrimitive::SLOW_RISE,
                   CompositePrimitive::QUICK_FALL, CompositePrimitive::LIGHT_TICK,
                   CompositePrimitive::LOW_TICK};
        return ndk::ScopedAStatus::ok();
    }
    ndk::ScopedAStatus getPrimitiveDuration(CompositePrimitive primitive, int32_t* result) override {
        auto pulse = primitivePulse(primitive);
        if (!pulse) return unsupported();
        *result = pulse->durationMs;
        return ndk::ScopedAStatus::ok();
    }

    ndk::ScopedAStatus compose(const std::vector<CompositeEffect>& composite,
                              const std::shared_ptr<IVibratorCallback>& callback) override {
        if (composite.empty() || composite.size() > 128) return illegalArgument();
        Work work{{}, callback, 0};
        for (const auto& item : composite) {
            if (item.delayMs < 0 || item.delayMs > 1000 ||
                !emerald::haptics::validScale(item.scale)) return illegalArgument();
            auto pulse = primitivePulse(item.primitive);
            if (!pulse) return unsupported();
            pulse->amplitude *= item.scale;
            work.steps.push_back(Step{*pulse, item.delayMs, pulse->durationMs, false});
        }
        std::lock_guard<std::mutex> lock(mLock);
        if (!readyLocked()) return illegalState();
        cancelLocked();
        mPending = std::move(work);
        mCondition.notify_all();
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
    struct Step {
        Pulse pulse;
        int32_t delayMs;
        int32_t durationMs;
        bool started;
    };
    struct Work {
        std::vector<Step> steps;
        std::shared_ptr<IVibratorCallback> callback;
        int32_t constantMs;
    };

    static ndk::ScopedAStatus illegalArgument() {
        return ndk::ScopedAStatus::fromExceptionCode(EX_ILLEGAL_ARGUMENT);
    }
    static ndk::ScopedAStatus illegalState() {
        return ndk::ScopedAStatus::fromExceptionCode(EX_ILLEGAL_STATE);
    }
    static ndk::ScopedAStatus unsupported() {
        return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
    }

    bool readyLocked() {
        // F0/OSC measurement nodes are deliberately never read or written:
        // even reads of f0 can run calibration and change the trim.
        if (mNodes != nullptr) {
            const char* missing = nullptr;
            if (!allWritable(*mNodes, &missing)) {
                ALOGE("Need writable %s: %s", missing, std::strerror(errno));
                return false;
            }
            return true;
        }
        for (const HapticNodes* candidate : {&kAwinicNodes, &kFoursemiNodes}) {
            if (allWritable(*candidate)) {
                mNodes = candidate;
                ALOGI("Selected haptic controller: %s", mNodes->name);
                return true;
            }
        }
        ALOGE("No writable haptic controller found (checked 6-005a and 6-0034)");
        return false;
    }

    bool setGainLocked(float amplitude) {
        if (mNodes == nullptr) return false;
        const int gain = emerald::haptics::compensatedGain(amplitude, mBatteryMv.load());
        // Same 4.2V reference as the stock driver, bounded to the LED API's
        // nominal 128 maximum. Both battery ADC paths cost ~30ms: monitor on a
        // separate thread, never stop playback or delay a key for a reading.
        if (!writeValue(mNodes->compensationPath, 0) || !writeValue(mNodes->gainPath, gain)) {
            ALOGE("gain_store(%d) failed: %s", gain, std::strerror(errno));
            return false;
        }
        mLastGain = gain;
        return true;
    }

    void monitorVoltage() {
        std::unique_lock<std::mutex> lock(mLock);
        while (!mExit) {
            lock.unlock();
            updateVoltage();
            lock.lock();
            mCondition.wait_for(lock, std::chrono::seconds(30), [this] { return mExit; });
        }
    }

    void updateVoltage() {
        char voltage[32] = {};
        const int fd = open(kVoltagePath, O_RDONLY | O_CLOEXEC);
        const ssize_t length = fd < 0 ? -1 : read(fd, voltage, sizeof(voltage) - 1);
        if (fd >= 0) close(fd);
        const long microvolts = length > 0 ? std::strtol(voltage, nullptr, 10) : 0;
        if (microvolts < 2500000 || microvolts > 5500000) {
            ALOGE("Invalid battery voltage for haptic compensation: %ld", microvolts);
            return;
        }
        mBatteryMv.store(microvolts / 1000);
    }

    void stopLocked() {
        mConstant = false;
        if (mRamActive && mNodes != nullptr) {
            writeValue(mNodes->brightnessPath, 0);
            mRamActive = false;
        }
    }

    void cancelLocked() {
        ++mGeneration;
        mPending.reset();
        stopLocked();
        mCondition.notify_all();
    }

    bool setGainOnlyLocked(float amplitude) {
        if (mNodes == nullptr) return false;
        const int gain = emerald::haptics::compensatedGain(amplitude, mBatteryMv.load());
        if (!writeValue(mNodes->gainPath, gain)) {
            ALOGE("gain_store(%d) failed: %s", gain, std::strerror(errno));
            return false;
        }
        mLastGain = gain;
        return true;
    }

    bool playPulseLocked(const Pulse& pulse, int32_t* durationMs) {
        *durationMs = pulse.durationMs;
        stopLocked();
        // Zero scale is silence, retaining its timeline duration.
        if (pulse.waveId == 0 || emerald::haptics::hardwareGain(pulse.amplitude) == 0) return true;
        if (mNodes == nullptr) return false;
        const std::string sequence = "0 " + std::to_string(pulse.waveId);
        if (!writeText(mNodes->sequencePath, sequence) || !writeText(mNodes->sequencePath, "1 0") ||
            !writeText(mNodes->loopPath, "0 0") || !setGainLocked(pulse.amplitude) ||
            !writeValue(mNodes->brightnessPath, 1)) return false;
        mRamActive = true;
#ifdef EMERALD_HAPTICS_DEBUG
        ALOGI("RAM wave=%d scale=%.4f compensatedGain=%d duration=%dms", pulse.waveId,
              pulse.amplitude, mLastGain, *durationMs);
#endif
        return true;
    }

    bool playEnvelopeLocked(const Pulse& pulse, std::unique_lock<std::mutex>& lock,
                            uint64_t generation, bool* ok) {
        *ok = true;
        stopLocked();
        if (pulse.waveId == 0 || emerald::haptics::hardwareGain(pulse.amplitude) == 0) {
            return waitLocked(lock, pulse.durationMs, generation);
        }
        if (mNodes == nullptr) {
            *ok = false;
            return false;
        }
        const float initialAmp = pulse.amplitude * envelopeFactor(pulse.envelope, 0.0f);
        if (!writeText(mNodes->sequencePath, "0 b") || !writeText(mNodes->sequencePath, "1 0") ||
            !writeText(mNodes->loopPath, "0 f") || !setGainLocked(initialAmp) ||
            !writeValue(mNodes->brightnessPath, 1)) {
            *ok = false;
            return false;
        }
        mRamActive = true;
#ifdef EMERALD_HAPTICS_DEBUG
        ALOGI("RAM envelope=%d scale=%.4f initialGain=%d duration=%dms",
              static_cast<int>(pulse.envelope), pulse.amplitude, mLastGain, pulse.durationMs);
#endif
        const int32_t stepMs = envelopeStepMs(pulse.envelope);
        int32_t elapsed = 0;
        while (elapsed < pulse.durationMs) {
            const int32_t waitMs = std::min(stepMs, pulse.durationMs - elapsed);
            if (!waitLocked(lock, waitMs, generation)) return false;
            elapsed += waitMs;
            if (elapsed < pulse.durationMs) {
                const float t = static_cast<float>(elapsed) / static_cast<float>(pulse.durationMs);
                const float amp = pulse.amplitude * envelopeFactor(pulse.envelope, t);
                if (!setGainOnlyLocked(amp)) {
                    *ok = false;
                    return false;
                }
            }
        }
        if (mGeneration == generation) stopLocked();
        return true;
    }

    bool playConstantLocked(int32_t /*durationMs*/) {
        stopLocked();
        if (mNodes == nullptr) return false;
        // Wave 11 is the original stock repeating waveform (effect boundary
        // 10 + 1), also used by FF_CONSTANT. Use the same synchronous path as
        // transients so amplitude changes do not race queued FF work.
        if (!writeText(mNodes->sequencePath, "0 b") || !writeText(mNodes->sequencePath, "1 0") ||
            !writeText(mNodes->loopPath, "0 f") || !setGainLocked(mAmplitude) ||
            !writeValue(mNodes->brightnessPath, 1)) return false;
        mConstant = true;
        mRamActive = true;
        return true;
    }

    bool waitLocked(std::unique_lock<std::mutex>& lock, int32_t ms, uint64_t generation) {
        return !mCondition.wait_for(lock, std::chrono::milliseconds(ms), [this, generation] {
            return mExit || mGeneration != generation;
        });
    }

    void run() {
        std::unique_lock<std::mutex> lock(mLock);
        while (!mExit) {
            mCondition.wait(lock, [this] { return mExit || mPending.has_value(); });
            if (mExit) break;
            Work work = std::move(*mPending);
            mPending.reset();
            const uint64_t generation = mGeneration;
            bool complete = true;
            if (work.constantMs > 0) {
                complete = waitLocked(lock, work.constantMs, generation);
            } else {
                for (auto& step : work.steps) {
                    if (!waitLocked(lock, step.delayMs, generation)) { complete = false; break; }
                    if (!step.started && step.pulse.envelope != Envelope::NONE) {
                        bool ok = true;
                        if (!playEnvelopeLocked(step.pulse, lock, generation, &ok)) {
                            if (!ok) ALOGE("Envelope playback failed");
                            complete = false;
                            break;
                        }
                        continue;
                    }
                    if (!step.started && !playPulseLocked(step.pulse, &step.durationMs)) {
                        ALOGE("Composition playback failed");
                        complete = false;
                        break;
                    }
                    if (!waitLocked(lock, step.durationMs, generation)) { complete = false; break; }
                }
            }
            if (mGeneration == generation) stopLocked();
            if (complete && work.callback) {
                lock.unlock();
                work.callback->onComplete();
                lock.lock();
            }
        }
    }

    const HapticNodes* mNodes = nullptr;
    int mLastGain = 0;
    std::atomic<int> mBatteryMv{4200};
    float mAmplitude = 1.0f;
    bool mConstant = false;
    bool mRamActive = false;
    bool mExit = false;
    uint64_t mGeneration = 0;
    std::mutex mLock;
    std::condition_variable mCondition;
    std::optional<Work> mPending;
    std::thread mWorker;
    std::thread mVoltageWorker;
};

}  // namespace

int main() {
    ABinderProcess_setThreadPoolMaxThreadCount(0);
    auto vib = ndk::SharedRefBase::make<EmeraldVibrator>();
    const std::string instance = std::string(EmeraldVibrator::descriptor) + "/default";
    const binder_status_t status = AServiceManager_addService(vib->asBinder().get(), instance.c_str());
    if (status != STATUS_OK) {
        ALOGE("Failed to register %s: %d", instance.c_str(), status);
        return 1;
    }
    ALOGI("Registered %s (calibrated RAM haptics, build %s)", instance.c_str(),
#ifdef EMERALD_HAPTICS_DEBUG
          "debug"
#else
          "platform"
#endif
    );
    ABinderProcess_joinThreadPool();
    return 0;
}
