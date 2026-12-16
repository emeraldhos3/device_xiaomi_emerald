# SPDX-License-Identifier: Apache-2.0

"""Read Android display states in the HyperOS 308 battery screen monitor."""

from hashlib import sha256
from pathlib import Path


ORIGINAL_SHA256 = '74e9aca016bcaf141b23821d9771163b5aecff40c6c1d13944e6bc90e208020f'
PATCHED_SHA256 = '36ce8a8fe85312f7d6a399744488e1c05d48bb7b930cb93552fb0ff37e7fa8c2'

# Assembled from mi_thermald_screen_state.S at 0xa6300. Keep the original
# missing-device diagnostic at 0xa6360..0xa638b and the epilogue at 0xa64e0.
PREFIX = bytes.fromhex(
    '14008012550000102100001464656275672e74726163696e672e73637265656e5f'
    '7374617465003000'
).ljust(0x60, b'\0')
MONITOR = bytes.fromhex(
    'e00315aae103009182fcff7036430094e80340791fc50071c00000541fcd0071'
    '800000541fd10071f8079f1a02000014f8031f2a1f03146bc0010054a80000d0'
    '183d04b920230191d342009428035df8e00313aa00013fd620230191de420094'
    '9f06003140000054740b0094f403182a20008052d4430094e2ffff17'
).ljust(0x154, b'\0')


def fix_mi_thermald_screen_state(ctx, file, file_path, *args, **kwargs):
    """Apply the audited donor fixup, accepting its exact output on extraction."""
    path = Path(file_path)
    data = path.read_bytes()
    digest = sha256(data).hexdigest()
    if digest == PATCHED_SHA256:
        return
    if digest != ORIGINAL_SHA256:
        raise ValueError(f'emerald mi_thermald fixup refused unknown donor {file_path}: {digest}')
    patched = bytearray(data)
    patched[0xa6300:0xa6360] = PREFIX
    patched[0xa638c:0xa64e0] = MONITOR
    if sha256(patched).hexdigest() != PATCHED_SHA256:
        raise ValueError('emerald mi_thermald payload does not match the audited output')
    path.write_bytes(patched)
