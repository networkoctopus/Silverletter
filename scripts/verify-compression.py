#!/usr/bin/env python3
"""Check actual registry compression and compare an unchanged image config."""
import argparse
import json
from pathlib import Path

OCI = 'application/vnd.oci.image.manifest.v1+json'
OCI_CONFIG = 'application/vnd.oci.image.config.v1+json'
GZIP = {'application/vnd.oci.image.layer.v1.tar+gzip', 'application/vnd.docker.image.rootfs.diff.tar.gzip'}
ZSTD = 'application/vnd.oci.image.layer.v1.tar+zstd'
CHUNK_KEYS = ('io.github.containers.zstd-chunked.manifest-checksum',
              'io.github.containers.zstd-chunked.manifest-position')


def verify(manifest, compression, baseline=None):
    layers = manifest.get('layers', [])
    if not layers:
        raise ValueError('Expected an image manifest containing layers')
    if compression == 'zstd:chunked':
        # OCI manifest.md recommends this field but does not require it.
        # Older publishers omit it; config/layer descriptor types still apply.
        if (manifest.get('mediaType', OCI) != OCI
                or manifest.get('schemaVersion') != 2
                or manifest.get('config', {}).get('mediaType') != OCI_CONFIG):
            raise ValueError('zstd:chunked must use an OCI image manifest and config')
    for index, layer in enumerate(layers):
        kind = layer.get('mediaType')
        if compression == 'gzip' and kind not in GZIP:
            raise ValueError(f'Layer {index} is not gzip')
        if compression == 'zstd:chunked':
            if kind != ZSTD or not all(layer.get('annotations', {}).get(key) for key in CHUNK_KEYS):
                raise ValueError(f'Layer {index} lacks zstd:chunked compression/metadata')
    if baseline is not None:
        if manifest['config']['digest'] != baseline['config']['digest']:
            raise ValueError('Recompression changed image configuration or uncompressed layer identities')
        if len(layers) != len(baseline['layers']):
            raise ValueError('Recompression changed layer count')
        for before, after in zip(baseline['layers'], layers):
            if before.get('annotations', {}).get('ostree.components') != after.get('annotations', {}).get('ostree.components'):
                raise ValueError('Recompression changed the native packing plan')
    return sum(layer['size'] for layer in layers)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('manifest', type=Path)
    parser.add_argument('compression', choices=('gzip', 'zstd:chunked'))
    parser.add_argument('--baseline', type=Path)
    args = parser.parse_args()
    manifest = json.loads(args.manifest.read_text())
    baseline = json.loads(args.baseline.read_text()) if args.baseline else None
    total = verify(manifest, args.compression, baseline)
    print(f'{args.compression}: {len(manifest["layers"])} layers, {total / 2**20:.1f} MiB compressed layer payload')
    if baseline:
        original = verify(baseline, 'gzip')
        saved = original - total
        print(f'Against identical gzip source: {saved / 2**20:.1f} MiB ({saved / original:.1%}) smaller')
        print('Image config, uncompressed layer identities, and native packing plan are unchanged.')


if __name__ == '__main__':
    main()
