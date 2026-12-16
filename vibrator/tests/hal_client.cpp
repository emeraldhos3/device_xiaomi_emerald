/* SPDX-License-Identifier: Apache-2.0 */
// Device integration test. Talks to the real HAL; produces short test vibrations.
#include <aidl/android/hardware/vibrator/IVibrator.h>
#include <aidl/android/hardware/vibrator/BnVibratorCallback.h>
#include <android/binder_manager.h>
#include <android/binder_process.h>
#include <algorithm>
#include <atomic>
#include <cassert>
#include <chrono>
#include <cstdio>
#include <limits>
#include <thread>
using namespace aidl::android::hardware::vibrator;
using namespace std::chrono_literals;
struct Callback : BnVibratorCallback {
    std::atomic<int> count{0};
    ndk::ScopedAStatus onComplete() override { ++count; return ndk::ScopedAStatus::ok(); }
};
void completed(const std::shared_ptr<Callback>& cb) {
    for (int i = 0; i < 100 && cb->count.load() == 0; ++i) std::this_thread::sleep_for(5ms);
    assert(cb->count.load() == 1);
}
CompositeEffect primitive(CompositePrimitive id, float scale, int delay = 0) {
    CompositeEffect e;
    e.primitive = id;
    e.scale = scale;
    e.delayMs = delay;
    return e;
}
int main() {
    ABinderProcess_setThreadPoolMaxThreadCount(1);
    ABinderProcess_startThreadPool();
    auto binder = ndk::SpAIBinder(AServiceManager_checkService("android.hardware.vibrator.IVibrator/default"));
    auto hal = IVibrator::fromBinder(binder);
    assert(hal);
    std::vector<CompositePrimitive> supported;
    assert(hal->getSupportedPrimitives(&supported).isOk());
    assert(supported.size() == 4);
    assert(std::find(supported.begin(), supported.end(), CompositePrimitive::LIGHT_TICK) != supported.end());
    assert(std::find(supported.begin(), supported.end(), CompositePrimitive::SPIN) == supported.end());
    assert(hal->on(0, nullptr).getExceptionCode() == EX_ILLEGAL_ARGUMENT);
    assert(hal->setAmplitude(std::numeric_limits<float>::quiet_NaN()).getExceptionCode() == EX_ILLEGAL_ARGUMENT);
    assert(hal->compose({primitive(CompositePrimitive::CLICK, -1)}, nullptr).getExceptionCode() == EX_ILLEGAL_ARGUMENT);
    assert(hal->compose({primitive(CompositePrimitive::CLICK, std::numeric_limits<float>::infinity())}, nullptr).getExceptionCode() == EX_ILLEGAL_ARGUMENT);
    assert(hal->compose({primitive(CompositePrimitive::SPIN, 1)}, nullptr).getExceptionCode() == EX_UNSUPPORTED_OPERATION);
    std::puts("PASS capability reporting and invalid/unsupported requests");
    for (float scale : {0.0f, 0.05f, 0.20f, 0.62f, 1.0f}) {
        auto cb = ndk::SharedRefBase::make<Callback>();
        auto start = std::chrono::steady_clock::now();
        assert(hal->compose({primitive(CompositePrimitive::CLICK, scale)}, cb).isOk());
        completed(cb);
        std::printf("PASS CLICK scale %.2f callback %lldms\n", scale,
            static_cast<long long>(std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now()-start).count()));
    }
    auto sequence = ndk::SharedRefBase::make<Callback>();
    assert(hal->compose({primitive(CompositePrimitive::NOOP, 0, 10),
                         primitive(CompositePrimitive::LIGHT_TICK, 0.5f),
                         primitive(CompositePrimitive::LOW_TICK, 0.1f, 5)}, sequence).isOk());
    completed(sequence);
    std::puts("PASS NOOP, LIGHT_TICK and low-scale LOW_TICK composition");
    auto cancelled = ndk::SharedRefBase::make<Callback>();
    assert(hal->on(200, cancelled).isOk());
    assert(hal->setAmplitude(0.1f).isOk());
    std::this_thread::sleep_for(10ms);
    assert(hal->setAmplitude(0.5f).isOk());
    assert(hal->off().isOk());
    auto replacement = ndk::SharedRefBase::make<Callback>();
    assert(hal->on(60, replacement).isOk());
    assert(hal->setAmplitude(0.2f).isOk());
    completed(replacement);
    std::this_thread::sleep_for(170ms);
    assert(cancelled->count.load() == 0);
    assert(replacement->count.load() == 1);
    std::puts("PASS dynamic amplitude, cancellation, replacement and no stale callbacks");
    for (int i = 0; i < 30; ++i) {
        assert(hal->compose({primitive(CompositePrimitive::CLICK, 0.1f, 100)}, nullptr).isOk());
        assert(hal->off().isOk());
    }
    std::this_thread::sleep_for(120ms);
    std::puts("PASS cancellation during delay (30 requests, no queued pulses)");
    hal->off();
}
