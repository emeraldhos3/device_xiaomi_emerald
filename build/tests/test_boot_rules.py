#!/usr/bin/env python3
"""Exercise the actual patched make rules, without lunch or a ROM build."""
import ast
from pathlib import Path
import subprocess
import tempfile
import unittest

DEVICE = Path(__file__).resolve().parents[2]
ROOT = DEVICE.parents[2]
SOURCE = (ROOT / 'build/make/core/Makefile').read_text()


def run_make(body, variables, directory, target='test'):
    text = '\n'.join(f'{key} = {value}' for key, value in variables.items()) + '\n' + body
    return subprocess.check_output(['make', '--no-print-directory', '-f', '-', target],
                                   input=text, text=True, cwd=directory)


class BootRulesTest(unittest.TestCase):
    def test_kernel_only_boot_arguments(self):
        start = SOURCE.index('INTERNAL_BOOTIMAGE_ARGS :=')
        end = SOURCE.index('# kernel cmdline/base/pagesize in boot.', start)
        body = SOURCE[start:end] + '\ntest:\n\t@echo $(INTERNAL_BOOTIMAGE_ARGS)\n'
        with tempfile.TemporaryDirectory() as temp:
            for move in ('true', 'false'):
                output = run_make(body, {'BOARD_MOVE_GENERIC_RAMDISK_TO_VENDOR_BOOT': move,
                    'INSTALLED_RAMDISK_TARGET': 'generic.cpio', 'BUILDING_VENDOR_BOOT_IMAGE': 'true'}, temp)
                self.assertEqual('--ramdisk generic.cpio' in output, move == 'false')

    def test_vendor_platform_fragment_contains_generic_payload(self):
        start = SOURCE.index('# Exclude recovery files', SOURCE.index('INTERNAL_VENDOR_RAMDISK_TARGET :='))
        end = SOURCE.index('INSTALLED_VENDOR_RAMDISK_TARGET :=', start)
        body = SOURCE[start:end]
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / 'generic.cpio').touch()
            mock = root / 'mkbootfs'
            mock.write_text('#!/usr/bin/env python3\nimport sys\nprint(" ".join(sys.argv[1:]))\n')
            mock.chmod(0o755)
            output = run_make(body, {
                'BOARD_MOVE_GENERIC_RAMDISK_TO_VENDOR_BOOT': 'true',
                'BUILDING_VENDOR_BOOT_IMAGE': 'true',
                'BOARD_MOVE_RECOVERY_RESOURCES_TO_VENDOR_BOOT': 'true',
                'BOARD_INCLUDE_RECOVERY_RAMDISK_IN_VENDOR_BOOT': 'true',
                'INTERNAL_VENDOR_RAMDISK_TARGET': 'vendor.cpio',
                'INSTALLED_RAMDISK_TARGET': 'generic.cpio',
                'TARGET_VENDOR_RAMDISK_OUT': 'vendor_ramdisk',
                'TARGET_RAMDISK_OUT': 'generic_ramdisk', 'MKBOOTFS': str(mock), 'RAMDISK_NODE_LIST': 'nodes',
                'COMPRESSION_COMMAND': 'cat'}, temp, 'vendor.cpio')
            args = (root / 'vendor.cpio').read_text().split()
            self.assertEqual(args, ['-n', 'nodes', '-d', 'vendor_ramdisk', 'generic_ramdisk'])

    def test_target_files_and_signed_rebuild_keep_layout(self):
        start = SOURCE.index('\t@# Components of the boot image')
        end = SOURCE.index('ifdef INTERNAL_VENDOR_RAMDISK_FRAGMENTS', start)
        body = 'test:\n' + SOURCE[start:end] + '\nendif\n'
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            for directory in ['generic/system/bin', 'vendor/lib/modules']:
                (root / directory).mkdir(parents=True)
            (root / 'generic/init').write_text('first-stage init')
            (root / 'generic/system/bin/snapuserd').write_text('snapuserd')
            (root / 'vendor/lib/modules/test.ko').touch()
            run_make(body, {'BOARD_MOVE_GENERIC_RAMDISK_TO_VENDOR_BOOT': 'true',
                'BOARD_USES_GENERIC_KERNEL_IMAGE': 'true',
                'INSTALLED_VENDOR_BOOTIMAGE_TARGET': 'vendor_boot.img',
                'TARGET_RAMDISK_OUT': 'generic', 'TARGET_VENDOR_RAMDISK_OUT': 'vendor',
                'zip_root': 'package',
                'package_files-copy-root': 'mkdir -p $(2) && cp -a $(1)/. $(2)/'}, temp)
            self.assertFalse((root / 'package/BOOT/RAMDISK').exists())
            for name in ['init', 'system/bin/snapuserd', 'lib/modules/test.ko']:
                self.assertTrue((root / 'package/VENDOR_BOOT/RAMDISK' / name).is_file())
            start = SOURCE.index('$(INSTALLED_MISC_INFO_TARGET):\n')
            end = SOURCE.index('ifdef BOARD_FLASH_BLOCK_SIZE', start)
            run_make(SOURCE[start:end], {'INSTALLED_MISC_INFO_TARGET': 'misc_info.txt',
                'BOARD_MOVE_GENERIC_RAMDISK_TO_VENDOR_BOOT': 'true'}, temp, 'misc_info.txt')
            info = dict(line.split('=', 1) for line in (root / 'misc_info.txt').read_text().splitlines())
            module = ast.parse((ROOT / 'build/make/tools/releasetools/common.py').read_text())
            function = next(node for node in module.body if isinstance(node, ast.FunctionDef) and node.name == 'HasRamdisk')
            namespace = {}
            exec(compile(ast.Module(body=[function], type_ignores=[]), '<HasRamdisk>', 'exec'), namespace)
            self.assertFalse(namespace['HasRamdisk']('boot', info))
            self.assertTrue(namespace['HasRamdisk']('recovery', info))

    def test_signed_vendor_rebuild_preserves_device_nodes(self):
        import os
        module = ast.parse((ROOT / 'build/make/tools/releasetools/common.py').read_text())
        function = next(node for node in module.body if isinstance(node, ast.FunctionDef) and node.name == '_BuildVendorBootImage')
        captured = {}
        class StopAfterRamdisk(Exception):
            pass
        def make_ramdisk(*args, **kwargs):
            captured.update(kwargs)
            raise StopAfterRamdisk()
        from types import SimpleNamespace
        namespace = {'os': os, 'tempfile': SimpleNamespace(NamedTemporaryFile=lambda: None), '_MakeRamdisk': make_ramdisk,
                     'GetRamdiskFormat': lambda info: 'lz4'}
        exec(compile(ast.Module(body=[function], type_ignores=[]), '<vendor rebuild>', 'exec'), namespace)
        for enabled, expected in [('true', '/input/META/ramdisk_node_list'), ('false', None)]:
            with self.assertRaises(StopAfterRamdisk):
                namespace['_BuildVendorBootImage']('/input/VENDOR_BOOT', 'fs_config', 'vendor_boot',
                    {'generic_ramdisk_in_vendor_boot': enabled})
            self.assertEqual(captured['dev_node_file'], expected)

    def test_linker_exclusion_is_target_scoped_and_preserves_other_stubs(self):
        assignment = next(line for line in SOURCE.splitlines() if ': private_stub_vendor_libraries :=' in line)
        body = assignment + '\n$(vendor_linker_config_file):\n\t@echo $(private_stub_vendor_libraries)\n'
        with tempfile.TemporaryDirectory() as temp:
            output = run_make(body, {'vendor_linker_config_file': 'test',
                'BOARD_VENDOR_LINKER_CONFIG_EXCLUDED_STUB_LIBS': 'libcamera_metadata',
                'SOONG_STUB_VENDOR_LIBRARIES': 'libcamera_metadata.so libother.so'}, temp)
            self.assertEqual(output.strip(), 'libother.so')


if __name__ == '__main__':
    unittest.main()
