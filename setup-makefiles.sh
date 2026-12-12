#!/bin/bash
#
# SPDX-FileCopyrightText: 2026 emeraldhos3 contributors
# SPDX-License-Identifier: Apache-2.0
#

set -euo pipefail

MY_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
exec "${MY_DIR}/extract-files.sh" --regenerate_makefiles "$@"
