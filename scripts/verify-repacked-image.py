#!/usr/bin/env python3
"""Reject lost runtime configuration or labels after either rechunker."""
import argparse
import json


def verify(source, output, plain=False):
    for key in ('Architecture', 'Os'):
        if source[key] != output[key]:
            raise ValueError(f'Repacking changed {key}')
    for key in ('Env', 'Cmd', 'Entrypoint', 'User', 'WorkingDir', 'StopSignal',
                'ExposedPorts', 'Volumes', 'Healthcheck'):
        if source['Config'].get(key) != output['Config'].get(key):
            raise ValueError(f'Repacking changed container config: {key}')
    labels = output['Config'].get('Labels') or {}
    removed = {'ostree.commit', 'ostree.final-diffid'}
    for key, value in (source['Config'].get('Labels') or {}).items():
        if (plain and key in removed) or (not plain and key.startswith('ostree.')):
            continue
        if labels.get(key) != value:
            raise ValueError(f'Repacking lost image label: {key}')
    if plain and removed.intersection(labels):
        raise ValueError('Plain image still advertises an embedded OSTree commit')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('images', help='podman inspect JSON containing source and output')
    parser.add_argument('--plain', action='store_true')
    args = parser.parse_args()
    with open(args.images) as stream:
        source, output = json.load(stream)
    verify(source, output, args.plain)
    print(f'Repacked image verified: {len(output["RootFS"]["Layers"])} layers')


if __name__ == '__main__':
    main()
