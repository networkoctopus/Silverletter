#!/usr/bin/python3
"""Validate built extension payloads so source-only copies fail the image build."""
import argparse
import json
from pathlib import Path
import re
import xml.etree.ElementTree as ET


def validate(directory, uuid, shell_version):
    directory = Path(directory).resolve()
    metadata = json.loads((directory / 'metadata.json').read_text())
    if metadata['uuid'] != uuid or shell_version not in metadata['shell-version']:
        raise ValueError('Extension identity or GNOME Shell version mismatch')
    for entrypoint in ['extension.js', 'prefs.js']:
        if not (directory / entrypoint).is_file():
            raise ValueError(f'Missing built JavaScript entrypoint: {entrypoint}')
    for script in directory.rglob('*.js'):
        for relative in re.findall(r'''(?:from\s+|import\s*)['"](\.[^'"]+)['"]''', script.read_text()):
            imported = (script.parent / relative).resolve()
            if not imported.is_relative_to(directory) or not imported.is_file():
                raise ValueError(f'Missing or external relative JavaScript import in {script.name}: {relative}')
    schema_id = metadata['settings-schema']
    schemas = directory / 'schemas'
    if not (schemas / 'gschemas.compiled').is_file():
        raise ValueError('Missing compiled extension schemas')
    if not any(
        schema.get('id') == schema_id
        for path in schemas.glob('*.gschema.xml')
        for schema in ET.parse(path).getroot().findall('schema')
    ):
        raise ValueError('Metadata settings schema is absent from extension XML')
    return schema_id


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('uuid')
    parser.add_argument('shell_version')
    parser.add_argument('--check-gsettings', action='store_true')
    args = parser.parse_args()
    schema_id = validate(args.directory, args.uuid, args.shell_version)
    if args.check_gsettings:
        from gi.repository import Gio
        source = Gio.SettingsSchemaSource.new_from_directory(
            str(args.directory / 'schemas'), Gio.SettingsSchemaSource.get_default(), False)
        if source.lookup(schema_id, False) is None:
            raise SystemExit('Compiled extension schema cannot be loaded')
    print(f'Built extension validated: {args.uuid}, GNOME {args.shell_version}')
