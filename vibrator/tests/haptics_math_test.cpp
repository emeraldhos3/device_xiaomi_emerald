#include "../Haptics.h"
#include <cassert>
#include <limits>
using namespace emerald::haptics;
int main() {
    assert(hardwareGain(0) == 0);
    assert(hardwareGain(0.01f) == 40);
    assert(hardwareGain(0.02f) == 44);
    assert(hardwareGain(0.20f) == 74);
    assert(hardwareGain(0.50f) == 99);
    assert(hardwareGain(0.62f) == 107);
    assert(hardwareGain(1) == 128);
    int previous = -1;
    for (int i = 0; i <= 1000; ++i) {
        const float scale = i / 1000.0f;
        int gain = hardwareGain(scale);
        assert(gain >= previous && gain <= 128);
        previous = gain;
    }
    assert(compensatedGain(0, 3900) == 0);
    assert(compensatedGain(0.62f, 4200) == 107);
    assert(compensatedGain(0.62f, 3900) == 115);
    assert(compensatedGain(1, 3000) == 128);
    for (int mv = 2500; mv <= 5500; mv += 100) {
        int last = -1;
        for (int i = 0; i <= 1000; ++i) {
            int gain = compensatedGain(i / 1000.0f, mv);
            assert(gain >= last && gain <= 128);
            last = gain;
        }
    }
    assert(validScale(0) && validScale(1));
    assert(!validScale(-0.1f) && !validScale(1.1f));
    assert(!validScale(std::numeric_limits<float>::quiet_NaN()));
    assert(!validScale(std::numeric_limits<float>::infinity()));
}
