#!/usr/bin/env python3
"""Verify ELF fixups in source vendor inputs, optionally reproduce from a donor.

No images are opened or modified. Requires official extract-utils + patchelf 0.18
only when --donor is supplied.
"""
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

D = Path(__file__).resolve().parents[1]
ROOT = D.parents[2]
p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--vendor', type=Path, default=ROOT / 'vendor/xiaomi/emerald')
p.add_argument('--donor', type=Path)
args = p.parse_args()
fixups = json.loads((D / 'compat/blob-fixups.json').read_text())

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

if args.donor:
    sys.path.insert(0, str(ROOT / 'tools/extract-utils'))
    from extract_utils.file import File
    from extract_utils.fixups_blob import BlobFixupCtx
    spec = importlib.util.spec_from_file_location('emerald_extract', D / 'extract-files.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    files = {}
    for line in (D / 'proprietary-files.txt').read_text().splitlines():
        if line.strip() and not line.startswith('#'):
            entry = File(line)
            files[entry.dst] = entry

for name, changes in fixups.items():
    target = args.vendor / 'proprietary' / name
    dynamic = subprocess.check_output(['readelf', '-dW', str(target)], text=True)
    needed = re.findall(r'\(NEEDED\).*\[(.*?)\]', dynamic)
    for old, new in changes.get('replace_needed', {}).items():
        assert old not in needed and new in needed, (name, old, new)
    for library in changes.get('add_needed', []):
        assert needed.count(library) == 1, (name, library)
    if changes.get('fix_soname'):
        assert re.findall(r'\(SONAME\).*\[(.*?)\]', dynamic) == [target.name]
    if args.donor:
        with tempfile.TemporaryDirectory() as temp:
            pristine = Path(temp) / target.name
            shutil.copyfile(args.donor / files[name].src, pristine)
            module.blob_fixups[name].run(BlobFixupCtx(str(D)), files[name], str(pristine))
            assert sha(pristine) == sha(target), f'Non-reproducible extraction: {name}'
print(f'PASS: {len(fixups)} audited ELF fixups' + (' reproduced byte-for-byte from donor' if args.donor else ''))
