#!/usr/bin/python3
"""Prevent raw TypeScript or incomplete payloads from passing extension validation."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('extension_validation', ROOT / 'build_files/uupd/validate.py')
validation = importlib.util.module_from_spec(spec)
spec.loader.exec_module(validation)


class ExtensionPayload(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.uuid = 'test-indicator@example.invalid'
        self.metadata = {'uuid': self.uuid, 'shell-version': ['51'], 'settings-schema': 'org.example.indicator'}
        (self.root / 'metadata.json').write_text(json.dumps(self.metadata))
        (self.root / 'extension.js').write_text("import {value} from './lib/value.js';\n")
        (self.root / 'prefs.js').write_text('export default class Preferences {}\n')
        (self.root / 'lib').mkdir()
        (self.root / 'lib/value.js').write_text('export const value = true;\n')
        (self.root / 'schemas').mkdir()
        (self.root / 'schemas/gschemas.compiled').write_bytes(b'test placeholder')
        (self.root / 'schemas/test.gschema.xml').write_text(
            '<schemalist><schema id="org.example.indicator"/></schemalist>')

    def validate(self, shell='51'):
        return validation.validate(self.root, self.uuid, shell)

    def test_complete_payload(self):
        self.assertEqual(self.validate(), 'org.example.indicator')

    def test_typescript_source_is_not_an_entrypoint(self):
        (self.root / 'extension.js').rename(self.root / 'extension.ts')
        with self.assertRaisesRegex(ValueError, 'Missing built JavaScript'):
            self.validate()

    def test_missing_import_is_rejected(self):
        (self.root / 'lib/value.js').unlink()
        with self.assertRaisesRegex(ValueError, 'JavaScript import'):
            self.validate()

    def test_incompatible_shell_is_rejected(self):
        with self.assertRaisesRegex(ValueError, 'GNOME Shell version'):
            self.validate('50')

    def test_schema_id_must_match_metadata(self):
        (self.root / 'schemas/test.gschema.xml').write_text(
            '<schemalist><schema id="org.example.other"/></schemalist>')
        with self.assertRaisesRegex(ValueError, 'settings schema'):
            self.validate()


if __name__ == '__main__':
    unittest.main()
