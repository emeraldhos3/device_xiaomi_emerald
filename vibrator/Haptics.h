/* SPDX-License-Identifier: Apache-2.0 */
#pragma once

#include <algorithm>
#include <cmath>
#include <cstdint>

namespace emerald::haptics {

// aw8622x gain_store accepts the actual 0..128 hardware gain and applies the
// stock battery compensation. The HAL uses synchronous LED RAM playback to
// avoid FF's nonlinear gain encoding and asynchronous workers. The original
// driver enforces a 30/128 minimum drive for nonzero RAM pulses. Preserve that
// actuator threshold, but map the entire logical range above it instead of
// collapsing all weak scales to the same level. Zero must stay exact silence.
inline int hardwareGain(float amplitude) {
    if (amplitude <= 0.0f) return 0;
    return 30 + static_cast<int>(std::lround(std::clamp(amplitude, 0.0f, 1.0f) * 98));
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
