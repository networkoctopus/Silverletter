#!/usr/bin/env python3
"""Reject wrong registry formats, missing chunk metadata, and content drift."""
import copy
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location('compression', Path(__file__).resolve().parents[1] / 'scripts/verify-compression.py')
compression = importlib.util.module_from_spec(spec)
spec.loader.exec_module(compression)


class CompressionTests(unittest.TestCase):
    def setUp(self):
        self.gzip = {'schemaVersion': 2, 'mediaType': compression.OCI,
                     'config': {'mediaType': compression.OCI_CONFIG, 'digest': 'sha256:fixture'},
                     'layers': [{'mediaType': next(iter(compression.GZIP)), 'size': 100,
                                 'annotations': {'ostree.components': '["fixture"]'}}]}
        self.zstd = copy.deepcopy(self.gzip)
        self.zstd['layers'][0].update(mediaType=compression.ZSTD, size=75)
        self.zstd['layers'][0]['annotations'].update({key: 'fixture' for key in compression.CHUNK_KEYS})

    def test_identical_content_with_changed_compression(self):
        self.assertEqual(compression.verify(self.zstd, 'zstd:chunked', self.gzip), 75)

    def test_gzip_is_rejected_as_zstd(self):
        with self.assertRaises(ValueError):
            compression.verify(self.gzip, 'zstd:chunked')

    def test_plain_zstd_without_chunk_metadata_is_rejected(self):
        for key in compression.CHUNK_KEYS:
            manifest = copy.deepcopy(self.zstd)
            del manifest['layers'][0]['annotations'][key]
            with self.assertRaises(ValueError):
                compression.verify(manifest, 'zstd:chunked')

    def test_changed_config_is_rejected(self):
        self.zstd['config']['digest'] = 'sha256:different'
        with self.assertRaises(ValueError):
            compression.verify(self.zstd, 'zstd:chunked', self.gzip)

    def test_changed_packing_plan_is_rejected(self):
        del self.zstd['layers'][0]['annotations']['ostree.components']
        with self.assertRaises(ValueError):
            compression.verify(self.zstd, 'zstd:chunked', self.gzip)

    def test_changed_layer_count_is_rejected(self):
        self.zstd['layers'].append(copy.deepcopy(self.zstd['layers'][0]))
        with self.assertRaises(ValueError):
            compression.verify(self.zstd, 'zstd:chunked', self.gzip)

    def test_empty_manifest_is_rejected(self):
        with self.assertRaises(ValueError):
            compression.verify({'layers': []}, 'gzip')

    def test_non_oci_zstd_manifest_is_rejected(self):
        self.zstd['mediaType'] = 'application/vnd.docker.distribution.manifest.v2+json'
        with self.assertRaises(ValueError):
            compression.verify(self.zstd, 'zstd:chunked')

    def test_optional_top_level_media_type_can_be_omitted(self):
        del self.zstd['mediaType']
        self.assertEqual(compression.verify(self.zstd, 'zstd:chunked', self.gzip), 75)

    def test_missing_media_type_does_not_allow_docker_config(self):
        del self.zstd['mediaType']
        self.zstd['config']['mediaType'] = 'application/vnd.docker.container.image.v1+json'
        with self.assertRaises(ValueError):
            compression.verify(self.zstd, 'zstd:chunked')

    def test_invalid_schema_version_is_rejected(self):
        self.zstd['schemaVersion'] = 1
        with self.assertRaises(ValueError):
            compression.verify(self.zstd, 'zstd:chunked')

    def test_explicit_null_media_type_is_rejected(self):
        self.zstd['mediaType'] = None
        with self.assertRaises(ValueError):
            compression.verify(self.zstd, 'zstd:chunked')


if __name__ == '__main__':
    unittest.main()
