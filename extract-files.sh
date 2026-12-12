#!/bin/bash
#
# SPDX-FileCopyrightText: 2026 emeraldhos3 contributors
# SPDX-License-Identifier: Apache-2.0
#
# Shell entry point for the official LineageOS extract-utils Python backend.

set -euo pipefail

MY_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ANDROID_ROOT="$(cd -- "${MY_DIR}/../../.." && pwd)"
HELPER_DIR="${ANDROID_ROOT}/tools/extract-utils"

if [[ ! -f "${HELPER_DIR}/extract_utils/main.py" ]]; then
    echo "Missing LineageOS extract-utils: ${HELPER_DIR}" >&2
    echo "Sync tools/extract-utils from the platform manifest first." >&2
    exit 1
fi

export PYTHONPATH="${HELPER_DIR}${PYTHONPATH:+:${PYTHONPATH}}"
exec python3 "${MY_DIR}/extract-files.py" "$@"
