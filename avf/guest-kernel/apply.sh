#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
set -euo pipefail

if [[ $# != 1 ]]; then
    echo "Usage: $0 ANDROID_GUEST_KERNEL_SOURCE" >&2
    exit 2
fi

source_dir=$(realpath -e -- "$1")
patch_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
patch="$patch_dir/pkvm-memory-range-compat.patch"

if [[ ! -f "$source_dir/drivers/virt/coco/pkvm-guest/arm-pkvm-guest.c" ]]; then
    echo "Expected the Android Common Kernel source for the Debian guest" >&2
    exit 1
fi

if git -C "$source_dir" apply --reverse --check "$patch" 2>/dev/null; then
    echo "Emerald guest memory-sharing compatibility already applied"
else
    git -C "$source_dir" apply --check "$patch"
    git -C "$source_dir" apply "$patch"
fi
