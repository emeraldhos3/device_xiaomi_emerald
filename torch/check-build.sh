#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
# Standalone compile/link check for partial checkouts; ROM builds use Android.bp.
set -euo pipefail
if [ "$#" -ne 5 ]; then
    echo "Usage: $0 ANDROID_SOURCE NDK_ROOT AIDL_BIN DONOR_LIB64 OUT" >&2
    exit 2
fi
source_root=$(realpath "$1")
ndk=$(realpath "$2")
aidl=$(realpath "$3")
libs=$(realpath "$4")
mkdir -p "$5"
out=$(realpath "$5")
work=$(cd -- "$(dirname -- "$0")" && pwd)
llvm=$ndk/toolchains/llvm/prebuilt/linux-x86_64/bin
binder=$source_root/frameworks/native/libs/binder/ndk
api=$source_root/hardware/interfaces/camera/device/aidl/aidl_api/android.hardware.camera.device/3
mkdir -p "$out/aidl/src" "$out/aidl/include"
"$aidl" --lang=ndk --structured --stability=vintf --version=3 --hash=notfrozen \
    --out="$out/aidl/src" --header_out="$out/aidl/include" -I"$api" \
    "$api/android/hardware/camera/device/CameraMetadata.aidl"
"$llvm/aarch64-linux-android33-clang++" -std=c++17 -O2 -Wall -Wextra -Werror \
    -fvisibility=hidden -fPIC -shared -static-libstdc++ -DBINDER_STABILITY_SUPPORT \
    -I"$out/aidl/include" -I"$binder/include_cpp" -I"$binder/include_platform" \
    -I"$binder/include_ndk" -I"$source_root/system/media/camera/include" \
    -I"$source_root/system/core/libcutils/include" "$work/TorchStrength.cpp" \
    -L"$libs" -lbinder_ndk -lcamera_metadata -llog -ldl \
    -Wl,--build-id=sha1 -Wl,--no-undefined -Wl,-z,global \
    -Wl,--version-script="$work/exports.map" \
    -o "$out/libemerald_torch.so"
python3 - "$llvm/llvm-nm" "$out/libemerald_torch.so" "$work/exports.map" <<'PY'
import re
import subprocess
import sys
from pathlib import Path
expected = set(re.findall(r"^\s+(_ZN\w+);$", Path(sys.argv[3]).read_text(), re.M))
actual = {line.split()[-1] for line in subprocess.check_output(
    [sys.argv[1], "-D", "--defined-only", sys.argv[2]], text=True).splitlines() if line.split()}
if len(expected) != 5 or actual != expected:
    raise SystemExit(f"Unexpected exports: {actual ^ expected}")
print("Compiled arm64 shim with generated AIDL metadata; exactly five hook exports")
PY
