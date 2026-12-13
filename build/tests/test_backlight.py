#!/usr/bin/env python3
"""Compile/exercise the actual LightsService color conversion without Android."""
from pathlib import Path
import subprocess
import tempfile
import unittest

DEVICE = Path(__file__).resolve().parents[2]
ROOT = DEVICE.parents[2]

class BacklightTest(unittest.TestCase):
    def test_device_conversion_and_normal_rgb(self):
        source = (ROOT / 'frameworks/base/services/core/java/com/android/server/lights/LightsService.java').read_text()
        begin = source.index('                int brightnessInt = BrightnessSynchronizer.brightnessFloatToInt(brightness);')
        end = source.index('                setLightLocked(', begin)
        conversion = source[begin:end]
        java = '''public class BacklightTest {
static boolean EMERALD_BACKLIGHT_12BIT = true;
static class BrightnessSynchronizer {
    static int brightnessFloatToInt(float b) { return b <= 0f ? 0 : 1 + Math.round(254f * b); }
}
static class MathUtils {
    static float constrain(float v, float low, float high) { return Math.max(low, Math.min(v, high)); }
}
static class LightType { static final int BACKLIGHT = 0; }
static class HwLight { int type; }
static HwLight mHwLight = new HwLight();
static int color(float brightness) {
''' + conversion + '''
return color;
}
static void check(boolean value) { if (!value) throw new AssertionError(); }
public static void main(String[] args) {
    mHwLight.type = LightType.BACKLIGHT;
    check((color(0f) & 0xfff) == 0);
    check((color(-1f) & 0xfff) == 0);
    check((color(1f) & 0xfff) == 4095);
    check((color(2f) & 0xfff) == 4095);
    int previous = 0;
    java.util.Set<Integer> levels = new java.util.HashSet<>();
    for (int step = 1; step <= 100000; ++step) {
        int current = color(step / 100000f) & 0xfff;
        check(current >= previous);
        levels.add(current);
        previous = current;
    }
    check(levels.size() == 4095);
    for (int type : new int[]{0, 1}) {
        mHwLight.type = type;
        EMERALD_BACKLIGHT_12BIT = type != 0;
        for (int step = 0; step <= 255; ++step) {
            float brightness = step / 255f;
            int b = BrightnessSynchronizer.brightnessFloatToInt(brightness) & 0xff;
            check(color(brightness) == (0xff000000 | b << 16 | b << 8 | b));
        }
    }
}
}
'''
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)
            (path / 'BacklightTest.java').write_text(java)
            subprocess.run(['javac', 'BacklightTest.java'], cwd=temp, check=True)
            subprocess.run(['java', '-cp', temp, 'BacklightTest'], check=True)

if __name__ == '__main__':
    unittest.main()
