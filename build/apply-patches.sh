#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
# Source integration only: never touches build outputs or flashable packages.
set -euo pipefail
patch_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/patches" && pwd)
android_root=$(cd -- "$patch_dir/../../../../.." && pwd)
projects=(build/make frameworks/base packages/modules/Bluetooth)
patches=(build-make.patch frameworks-base.patch bluetooth-a2dp-pending-start.patch)
pending=()
# Validate the complete series before changing any project.
for i in "${!projects[@]}"; do
    project=$android_root/${projects[i]}
    patch=$patch_dir/${patches[i]}
    if git -C "$project" apply --reverse --check "$patch" 2>/dev/null; then
        echo "Emerald ${projects[i]} integration already applied"
    elif git -C "$project" apply --check "$patch"; then
        pending+=("$i")
    else
        echo "${projects[i]} changed: review the Emerald source patch before building" >&2
        exit 1
    fi
done
for i in "${pending[@]}"; do
    git -C "$android_root/${projects[i]}" apply "$patch_dir/${patches[i]}"
    echo "Applied Emerald ${projects[i]} source integration"
done

# Ensure vendor/xiaomi/emerald-platform-deps is a real directory (not a <linkfile> symlink)
# so Soong resolves its package path as //vendor/xiaomi/emerald-platform-deps for visibility.
deps_src="$android_root/device/xiaomi/emerald/vendor-platform-deps"
deps_dst="$android_root/vendor/xiaomi/emerald-platform-deps"
if [ -L "$deps_dst" ]; then
    rm -rf "$deps_dst"
fi
mkdir -p "$deps_dst"
cp "$deps_src/Android.bp.in" "$deps_dst/Android.bp"
cp "$deps_src/packages.mk" "$deps_src/anchor.c" "$deps_dst/"
echo "Synced vendor/xiaomi/emerald-platform-deps directory"
