#!/usr/bin/python3
"""Exercise user-data preservation when switching to the image's Toshy runtime."""
import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('toshy_setup', ROOT / 'build_files/toshy/user-setup.py')
setup = importlib.util.module_from_spec(spec)
spec.loader.exec_module(setup)


spec = importlib.util.spec_from_file_location('toshy_release', ROOT / 'build_files/toshy/release.py')
release = importlib.util.module_from_spec(spec)
spec.loader.exec_module(release)


class ReleaseSelection(unittest.TestCase):
    baseline = {'TOSHY_TAG': 'Toshy_v26.12.5', 'TOSHY_REVISION': 'a' * 40}

    def setUp(self):
        self.latest = dict(tag_name='Toshy_v26.12.10', draft=False, prerelease=False)

    def test_new_stable_release_resolves_tag_to_commit(self):
        responses = [json.dumps(self.latest), json.dumps({'sha': 'b' * 40})]
        with mock.patch.object(release, 'download', side_effect=responses) as download:
            self.assertEqual(release.resolve(self.baseline), ('Toshy_v26.12.10', 'b' * 40))
            download.assert_called_with(f'{release.API}/commits/Toshy_v26.12.10')

    def test_reject_invalid_releases(self):
        for change in [dict(draft=True), dict(prerelease=True), dict(tag_name='main'),
                       dict(tag_name='Toshy_v26.12.4')]:
            with self.subTest(change=change), mock.patch.object(
                    release, 'download', return_value=json.dumps(self.latest | change)):
                with self.assertRaises(ValueError):
                    release.resolve(self.baseline)

    def test_reject_moved_baseline_tag(self):
        self.latest['tag_name'] = self.baseline['TOSHY_TAG']
        responses = [json.dumps(self.latest), json.dumps({'sha': 'b' * 40})]
        with mock.patch.object(release, 'download', side_effect=responses):
            with self.assertRaisesRegex(ValueError, 'tag moved'):
                release.resolve(self.baseline)


class RuntimeMigration(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.home = Path(self.temporary.name) / 'home'
        self.state = self.home / '.local/state'
        self.config = self.home / '.config/toshy'
        self.runtime = Path(self.temporary.name) / 'image-runtime'
        self.config.mkdir(parents=True)
        (self.config / 'toshy_config.py').write_text('# personal shortcuts\n')
        (self.config / 'toshy_user_preferences.sqlite').write_bytes(b'preferences')

    def prepare(self):
        with contextlib.redirect_stdout(io.StringIO()):
            return setup.prepare_user(self.home, self.state, self.runtime)

    def test_legacy_runtime_is_retained_and_user_settings_survive(self):
        (self.config / '.venv/bin').mkdir(parents=True)
        (self.config / '.venv/bin/python').write_bytes(b'old-interpreter')
        backup, previous = self.prepare()
        self.assertIsNone(previous)
        self.assertEqual((backup / 'legacy-venv/bin/python').read_bytes(), b'old-interpreter')
        self.assertFalse((self.config / '.venv').exists())
        self.assertEqual((self.config / 'toshy_config.py').read_text(), '# personal shortcuts\n')
        self.assertEqual((backup / 'config/toshy_user_preferences.sqlite').read_bytes(), b'preferences')
        self.assertEqual(os.readlink(self.state / 'toshy/runtime'), str(self.runtime))
        self.assertEqual(backup.stat().st_mode & 0o777, 0o700)

    def test_failure_restores_config_venv_and_existing_runtime_link(self):
        (self.config / '.venv').mkdir()
        (self.state / 'toshy').mkdir(parents=True)
        link = self.state / 'toshy/runtime'
        link.symlink_to('/previous-runtime')
        backup, previous = self.prepare()
        (self.config / 'toshy_config.py').write_text('partially replaced config')
        with contextlib.redirect_stdout(io.StringIO()):
            setup.restore_user(self.home, self.state, backup, previous)
        self.assertEqual((self.config / 'toshy_config.py').read_text(), '# personal shortcuts\n')
        self.assertTrue((self.config / '.venv').is_dir())
        self.assertEqual(os.readlink(link), '/previous-runtime')
        self.assertEqual((backup / 'failed-config/toshy_config.py').read_text(), 'partially replaced config')

    def test_existing_runtime_directory_is_not_replaced(self):
        (self.state / 'toshy/runtime').mkdir(parents=True)
        with self.assertRaises(RuntimeError):
            self.prepare()
        self.assertTrue((self.state / 'toshy/runtime').is_dir())
        self.assertEqual((self.config / 'toshy_config.py').read_text(), '# personal shortcuts\n')

    def test_runtime_link_failure_restores_the_legacy_environment(self):
        (self.config / '.venv').mkdir()
        with mock.patch.object(Path, 'symlink_to', side_effect=OSError('link failed')):
            with self.assertRaises(OSError):
                self.prepare()
        self.assertTrue((self.config / '.venv').is_dir())
        self.assertEqual((self.config / 'toshy_config.py').read_text(), '# personal shortcuts\n')

    def test_fresh_user_and_repeated_setup(self):
        (self.config / 'toshy_config.py').unlink()
        (self.config / 'toshy_user_preferences.sqlite').unlink()
        self.config.rmdir()
        first, _ = self.prepare()
        self.assertFalse((first / 'config').exists())
        self.config.mkdir(parents=True)
        (self.config / 'toshy_config.py').write_text('new personal config')
        second, _ = self.prepare()
        self.assertNotEqual(first, second)
        self.assertEqual((second / 'config/toshy_config.py').read_text(), 'new personal config')


if __name__ == '__main__':
    unittest.main()
