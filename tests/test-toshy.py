#!/usr/bin/python3
"""Exercise user-data preservation when switching to the image's Toshy runtime."""
import contextlib
import hashlib
import importlib.util
import io
import os
from pathlib import Path
import tarfile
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


class MainBranchSelection(unittest.TestCase):
    def test_resolves_only_main(self):
        with mock.patch.object(release.subprocess, 'check_output',
                               return_value='a' * 40 + '\trefs/heads/main\n') as run:
            self.assertEqual(release.resolve(), 'a' * 40)
            self.assertEqual(run.call_args.args[0][-1], 'refs/heads/main')

    def test_reject_invalid_refs(self):
        for output in ['', 'bad\trefs/heads/main', 'a' * 40 + '\trefs/tags/main',
                       'a' * 40 + '\trefs/heads/other']:
            with self.subTest(output=output), mock.patch.object(
                    release.subprocess, 'check_output', return_value=output):
                with self.assertRaises(ValueError):
                    release.resolve()

    def test_download_by_commit_and_verify_archive(self):
        revision = 'a' * 40
        with tempfile.TemporaryDirectory() as directory:
            archive = Path(directory) / 'source.tar.gz'
            with tarfile.open(archive, 'w:gz', pax_headers={'comment': revision}) as source:
                source.addfile(tarfile.TarInfo('setup_toshy.py'))
            digest = hashlib.sha256(archive.read_bytes()).hexdigest()
            with mock.patch.object(release, 'resolve', side_effect=[revision, 'b' * 40]), \
                    mock.patch.object(release.subprocess, 'run') as download:
                self.assertEqual(release.fetch(archive), ('main', revision, digest))
                self.assertIn(f'https://codeload.github.com/RedBearAK/Toshy/tar.gz/{revision}',
                              download.call_args.args[0])
                with self.assertRaisesRegex(ValueError, 'Unexpected commit'):
                    release.fetch(archive)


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
