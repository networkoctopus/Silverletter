#!/usr/bin/env python3
"""Guard metadata when converting an OSTree-derived image to plain bootc."""
import copy
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location(
    'repacking', Path(__file__).resolve().parents[1] / 'scripts/verify-repacked-image.py')
repacking = importlib.util.module_from_spec(spec)
spec.loader.exec_module(repacking)


class RepackingTests(unittest.TestCase):
    def setUp(self):
        self.source = {'Architecture': 'amd64', 'Os': 'linux', 'Config': {
            'Env': ['SILVERLETTER_HARDWARE_PROFILE=macbook9'],
            'Entrypoint': ['/bin/bash'], 'Cmd': ['-l'], 'User': '0',
            'WorkingDir': '/', 'Labels': {
                'containers.bootc': '1', 'org.opencontainers.image.revision': 'source',
                'ostree.commit': 'old', 'ostree.final-diffid': 'old',
            }}}
        self.output = copy.deepcopy(self.source)
        for label in ('ostree.commit', 'ostree.final-diffid'):
            del self.output['Config']['Labels'][label]

    def test_documented_plain_conversion_is_accepted(self):
        repacking.verify(self.source, self.output, plain=True)

    def test_stale_commit_label_is_rejected(self):
        self.output['Config']['Labels']['ostree.commit'] = 'old'
        with self.assertRaises(ValueError):
            repacking.verify(self.source, self.output, plain=True)

    def test_hardware_environment_or_architecture_loss_is_rejected(self):
        for change in ('Env', 'Architecture'):
            output = copy.deepcopy(self.output)
            if change == 'Env':
                output['Config']['Env'] = []
            else:
                output['Architecture'] = 'arm64'
            with self.assertRaises(ValueError):
                repacking.verify(self.source, output, plain=True)

    def test_bootc_and_revision_labels_are_required(self):
        for key in ('containers.bootc', 'org.opencontainers.image.revision'):
            output = copy.deepcopy(self.output)
            del output['Config']['Labels'][key]
            with self.assertRaises(ValueError):
                repacking.verify(self.source, output, plain=True)

    def test_native_export_can_regenerate_ostree_labels(self):
        self.output['Config']['Labels']['ostree.commit'] = 'new'
        repacking.verify(self.source, self.output)


if __name__ == '__main__':
    unittest.main()
