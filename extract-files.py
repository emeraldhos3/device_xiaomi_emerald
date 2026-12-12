#!/usr/bin/env -S PYTHONPATH=../../../tools/extract-utils python3
#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#
# Device configuration for the official LineageOS extract-utils backend.
# Use extract-files.sh to run from any working directory.
# proprietary-files.txt selects files; proprietary-firmware.txt selects firmware.
# The current lists describe the inherited OS3.0.305.0.WNFMIXM donor. Auditing
# and updating them for OS3.0.308.0.WNFMIXM is a separate migration step.
# DLKM partition images are handled separately by extract-images.sh.
#

from extract_utils.fixups_blob import (
    blob_fixups_user_type,
)
from extract_utils.main import (
    ExtractUtils,
    ExtractUtilsModule,
)

namespace_imports = [
    'hardware/mediatek',
]

blob_fixups: blob_fixups_user_type = {
}  # fmt: skip

module = ExtractUtilsModule(
    'emerald',
    'xiaomi',
    blob_fixups=blob_fixups,
    namespace_imports=namespace_imports,
    add_firmware_proprietary_file=True,
)

if __name__ == '__main__':
    utils = ExtractUtils.device(module)
    utils.run()
