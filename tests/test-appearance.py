#!/usr/bin/env python3
"""Exercise verified caching, safe extraction, and offline Firefox preparation."""
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import tarfile
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('appearance', ROOT / 'build_files/post-deploy-setup/appearance.py')
appearance = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(appearance)


def archive_bytes(name='MacTahoe-gtk-theme-revision/tweaks.sh', contents=b'upstream helper'):
    output = io.BytesIO()
    with tarfile.open(fileobj=output, mode='w:gz') as archive:
        info = tarfile.TarInfo(name)
        info.size = len(contents)
        archive.addfile(info, io.BytesIO(contents))
    return output.getvalue()


class AppearanceTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.cache = self.root / 'cache'
        self.payload = archive_bytes()
        self.spec = {'revision': 'revision', 'sha256': hashlib.sha256(self.payload).hexdigest()}

    def test_verified_download_is_reused_offline(self):
        with patch.object(appearance, 'urlopen', return_value=io.BytesIO(self.payload)) as download:
            path = appearance.verified_archive('MacTahoe-gtk-theme', self.spec, self.cache)
            self.assertEqual(download.call_count, 1)
        with patch.object(appearance, 'urlopen', side_effect=AssertionError('offline')):
            self.assertEqual(appearance.verified_archive('MacTahoe-gtk-theme', self.spec, self.cache), path)

    def test_checksum_failure_never_publishes_cache(self):
        with patch.object(appearance, 'urlopen', return_value=io.BytesIO(b'incomplete')):
            with self.assertRaisesRegex(ValueError, 'Checksum'):
                appearance.verified_archive('MacTahoe-gtk-theme', self.spec, self.cache)
        self.assertEqual(list(self.cache.iterdir()), [])

    def test_corrupt_cache_can_be_repaired(self):
        self.cache.mkdir()
        target = self.cache / 'MacTahoe-gtk-theme-revision.tar.gz'
        target.write_bytes(b'corrupt')
        with patch.object(appearance, 'urlopen', return_value=io.BytesIO(self.payload)):
            appearance.verified_archive('MacTahoe-gtk-theme', self.spec, self.cache)
        self.assertEqual(target.read_bytes(), self.payload)

    def test_extract_rejects_escape_from_destination(self):
        archive = self.root / 'escape.tar.gz'
        archive.write_bytes(archive_bytes('../escaped'))
        with self.assertRaises(tarfile.FilterError):
            appearance.unpack(archive, self.root / 'extract')
        self.assertFalse((self.root / 'escaped').exists())

    def test_firefox_helper_can_be_prepared_again_offline(self):
        specs = {'MacTahoe-gtk-theme': self.spec}
        with patch.object(appearance, 'urlopen', return_value=io.BytesIO(self.payload)):
            source = appearance.firefox_source(specs, self.cache, self.root / 'data')
        (source / 'tweaks.sh').write_text('modified locally')
        with patch.object(appearance, 'urlopen', side_effect=AssertionError('offline')):
            restored = appearance.firefox_source(specs, self.cache, self.root / 'data')
        self.assertEqual((restored / 'tweaks.sh').read_bytes(), b'upstream helper')

    def test_pins_are_complete(self):
        specs = json.loads((ROOT / 'build_files/post-deploy-setup/appearance-sources.json').read_text())
        for value in specs.values():
            self.assertRegex(value['revision'], r'^[0-9a-f]{40}$')
            self.assertRegex(value['sha256'], r'^[0-9a-f]{64}$')


if __name__ == '__main__':
    unittest.main()
