#!/usr/bin/env python3
"""Exercise publication commands without a registry or container build."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class PublicationTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.work = Path(self.temporary.name)
        manifest = {
            'schemaVersion': 2,
            'mediaType': 'application/vnd.oci.image.manifest.v1+json',
            'config': {'mediaType': 'application/vnd.oci.image.config.v1+json',
                       'digest': 'sha256:config'},
            'layers': [{'mediaType': 'application/vnd.oci.image.layer.v1.tar+zstd',
                        'size': 100, 'annotations': {
                            'io.github.containers.zstd-chunked.manifest-checksum': 'fixture',
                            'io.github.containers.zstd-chunked.manifest-position': 'fixture'}}],
        }
        self.manifest = self.work / 'manifest.json'
        self.manifest.write_text(json.dumps(manifest))
        self.digest = 'sha256:' + hashlib.sha256(self.manifest.read_bytes()).hexdigest()
        mock = '''#!/usr/bin/env python3
import hashlib, json, os, pathlib, sys
args = sys.argv[1:]
tool = pathlib.Path(sys.argv[0]).name
with open(os.environ['COMMAND_LOG'], 'a') as log:
    log.write(json.dumps([tool, *args]) + '\\n')
payload = pathlib.Path(os.environ['MANIFEST']).read_bytes()
if tool == 'podman':
    assert args[0] == 'push'
    pathlib.Path(args[args.index('--digestfile') + 1]).write_text(
        'sha256:' + hashlib.sha256(payload).hexdigest())
elif args[0] == 'copy':
    assert '--preserve-digests' in args
elif args[0] == 'inspect':
    if os.environ.get('BAD_ALIAS') and args[-1].endswith(os.environ['BAD_ALIAS']):
        payload += b' '
    sys.stdout.buffer.write(payload)
else:
    raise AssertionError(args)
'''
        for name in ('podman', 'skopeo'):
            path = self.work / name
            path.write_text(mock)
            path.chmod(0o755)
        self.env = dict(os.environ, PATH=f'{self.work}:{os.environ["PATH"]}',
                        COMMAND_LOG=str(self.work / 'commands'), MANIFEST=str(self.manifest),
                        GITHUB_OUTPUT=str(self.work / 'output'),
                        GITHUB_STEP_SUMMARY=str(self.work / 'summary'))

    def publish(self, tags='testing testing.20261217', legacy=''):
        return subprocess.run(['bash', str(ROOT / 'scripts/publish-image.sh'),
                               'localhost/fixture:chunked', 'ghcr.io/example/fixture', tags, legacy],
                              env=self.env, text=True, capture_output=True)

    def test_compresses_once_and_copies_alias_from_digest(self):
        result = self.publish()
        self.assertEqual(result.returncode, 0, result.stderr)
        commands = [json.loads(line) for line in (self.work / 'commands').read_text().splitlines()]
        self.assertEqual(sum(cmd[0] == 'podman' for cmd in commands), 1)
        copies = [cmd for cmd in commands if cmd[:2] == ['skopeo', 'copy']]
        self.assertEqual(copies, [['skopeo', 'copy', '--preserve-digests',
                                  f'docker://ghcr.io/example/fixture@{self.digest}',
                                  'docker://ghcr.io/example/fixture:testing.20261217']])
        self.assertEqual((self.work / 'output').read_text(), f'digest={self.digest}\n')

    def test_legacy_repository_receives_every_tag_from_same_digest(self):
        tags = ['latest', 'latest.20261217', '20261217']
        result = self.publish(' '.join(tags), legacy='ghcr.io/example/old')
        self.assertEqual(result.returncode, 0, result.stderr)
        commands = [json.loads(line) for line in (self.work / 'commands').read_text().splitlines()]
        self.assertEqual(sum(cmd[0] == 'podman' for cmd in commands), 1)
        copies = [cmd for cmd in commands if cmd[:2] == ['skopeo', 'copy']]
        self.assertEqual({cmd[-2] for cmd in copies}, {f'docker://ghcr.io/example/fixture@{self.digest}'})
        for tag in tags:
            target = f'docker://ghcr.io/example/old:{tag}'
            self.assertIn(target, [cmd[-1] for cmd in copies])
            self.assertIn(['skopeo', 'inspect', '--raw', target], commands)

    def test_legacy_mismatch_blocks_signing_output(self):
        self.env['BAD_ALIAS'] = '/old:testing'
        result = self.publish(legacy='ghcr.io/example/old')
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse((self.work / 'output').exists())

    def test_alias_manifest_change_prevents_success_output(self):
        self.env['BAD_ALIAS'] = ':testing.20261217'
        self.assertNotEqual(self.publish().returncode, 0)
        self.assertFalse((self.work / 'output').exists())

    def test_wrong_compression_stops_before_alias_copy(self):
        payload = json.loads(self.manifest.read_text())
        payload['layers'][0]['mediaType'] = 'application/vnd.oci.image.layer.v1.tar+gzip'
        self.manifest.write_text(json.dumps(payload))
        self.assertNotEqual(self.publish().returncode, 0)
        commands = (self.work / 'commands').read_text()
        self.assertNotIn('"copy"', commands)
        self.assertFalse((self.work / 'output').exists())

    def test_invalid_tag_is_rejected_before_publication(self):
        self.assertNotEqual(self.publish('testing bad/tag').returncode, 0)
        self.assertFalse((self.work / 'commands').exists())


if __name__ == '__main__':
    unittest.main()
