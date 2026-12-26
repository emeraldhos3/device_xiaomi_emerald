/* SPDX-License-Identifier: Apache-2.0 */
#pragma once

#include <algorithm>
#include <cmath>
#include <cstdint>

namespace emerald::haptics {

// Both aw8622x (6-005a) and fs3001 (6-0034) gain_store endpoints accept the
// 0..128 hardware gain range (clamping higher inputs to 0x80) and enforce a
// 30/128 minimum drive for nonzero RAM pulses. The HAL uses synchronous LED RAM
// playback to avoid FF's nonlinear gain encoding and asynchronous workers.
// Map positive logical scales onto 30..128 with a perceptual sqrt curve so
// weak/medium scales (such as slider ticks) stay crisp and distinct without
// saturating early; zero remains exact silence.
inline int hardwareGain(float amplitude) {
    if (amplitude <= 0.0f) return 0;
    const float clamped = std::clamp(amplitude, 0.0f, 1.0f);
    return 30 + static_cast<int>(std::lround(std::sqrt(clamped) * 98.0f));
}

inline bool validScale(float scale) {
    return std::isfinite(scale) && scale >= 0.0f && scale <= 1.0f;
}

inline int compensatedGain(float amplitude, int batteryMv) {
    // Stock aw8622x compensation uses 4200mV / VBAT. The public gain sysfs
    // endpoint clamps drive to 128; never bypass that bound with register I/O.
    return std::clamp(static_cast<int>(std::lround(
                          hardwareGain(amplitude) * 4200.0 / batteryMv)), 0, 128);
}

}  // namespace emerald::haptics
