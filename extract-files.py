#!/usr/bin/env -S PYTHONPATH=../../../tools/extract-utils python3
#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#
# Device configuration for the official LineageOS extract-utils backend.
# Use extract-files.sh to run from any working directory.
# proprietary-files.txt selects files; proprietary-firmware.txt selects firmware.
# The lists select files from OS3.0.308.0.WNFMIXM; vendor/odm sources are
# normalized to odm/ by the official backend before copying.
# The private vendor snapshot also supplies the stock DLKM images.
#

import json
from pathlib import Path

from compat.mi_thermald_fixup import fix_mi_thermald_screen_state

from extract_utils.fixups_blob import (
    blob_fixup,
    blob_fixups_user_type,
)
from extract_utils.main import (
    ExtractUtils,
    ExtractUtilsModule,
)

namespace_imports = [
    'hardware/mediatek',
]

# Explicit donor-audited consumers: do not inject shims into unrelated ELF files.
blob_fixups: blob_fixups_user_type = {}
for filename, changes in json.loads(
    (Path(__file__).parent / 'compat/blob-fixups.json').read_text()
).items():
    fixup = blob_fixup()
    if changes.get('mi_thermald_screen_state'):
        fixup.call(fix_mi_thermald_screen_state, need_tmp_dir=False)
    for old, new in changes.get('replace_needed', {}).items():
        fixup.replace_needed(old, new)
    for needed in changes.get('add_needed', []):
        fixup.add_needed(needed)
    for search, replace in changes.get('regex_replace', {}).items():
        fixup.regex_replace(search, replace)
    if changes.get('fix_soname'):
        fixup.fix_soname()
    blob_fixups[filename] = fixup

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
