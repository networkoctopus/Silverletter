#!/usr/bin/python3
"""Install pinned upstream appearance assets in standard user directories."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import tempfile
from urllib.request import urlopen


def manifest():
    path = Path('/usr/share/silverletter/appearance-sources.json')
    if not path.is_file():
        path = Path(__file__).with_name('appearance-sources.json')
    return json.loads(path.read_text())


def verified_archive(name, spec, cache):
    cache.mkdir(parents=True, exist_ok=True)
    target = cache / f'{name}-{spec["revision"]}.tar.gz'
    if target.is_file():
        with target.open('rb') as stream:
            if hashlib.file_digest(stream, 'sha256').hexdigest() == spec['sha256']:
                return target
    url = f'https://codeload.github.com/vinceliuice/{name}/tar.gz/{spec["revision"]}'
    print(f'Downloading {name}…', file=sys.stderr, flush=True)
    # Never leave a partial or unverified download at the reusable cache path.
    with tempfile.NamedTemporaryFile(dir=cache, delete=False) as output:
        temporary = Path(output.name)
        try:
            with urlopen(url, timeout=60) as response:
                shutil.copyfileobj(response, output)
            output.close()
            with temporary.open('rb') as stream:
                if hashlib.file_digest(stream, 'sha256').hexdigest() != spec['sha256']:
                    raise ValueError(f'Checksum mismatch for {name}')
            temporary.replace(target)
        finally:
            temporary.unlink(missing_ok=True)
    return target


def unpack(archive, destination):
    with tarfile.open(archive) as source:
        source.extractall(destination, filter='data')


def source_tree(name, specs, cache, destination):
    unpack(verified_archive(name, specs[name], cache), destination)
    return destination / f'{name}-{specs[name]["revision"]}'


def install_desktop(specs, cache, data):
    data.mkdir(parents=True, exist_ok=True)
    # Download and stage everything before replacing any installed theme.
    with tempfile.TemporaryDirectory(prefix='.silverletter-appearance-', dir=data) as temporary:
        stage = Path(temporary)
        themes, icons = stage / 'themes', stage / 'icons'
        themes.mkdir()
        icons.mkdir()
        for name in ('MacTahoe', 'WhiteSur'):
            tree = source_tree(f'{name}-gtk-theme', specs, cache, stage)
            for variant in ('Light', 'Dark'):
                unpack(tree / 'release' / f'{name}-{variant}.tar.xz', themes)
                for relative in ('gtk-3.0/gtk.css', 'gnome-shell/gnome-shell.css'):
                    if not (themes / f'{name}-{variant}' / relative).is_file():
                        raise ValueError(f'Incomplete {name} theme: {relative}')
            tree = source_tree(f'{name}-icon-theme', specs, cache, stage)
            subprocess.run(['bash', str(tree / 'install.sh'), '-d', str(icons)], check=True)
        cursors = source_tree('WhiteSur-cursors', specs, cache, stage)
        for variant in ('WhiteSur', 'WhiteSur-light', 'WhiteSur-dark'):
            shutil.copytree(cursors / 'dist/cursors', icons / variant / 'cursors', symlinks=True)
        for name in ('MacTahoe', 'WhiteSur'):
            for suffix in ('', '-light', '-dark'):
                entry = icons / f'{name}{suffix}'
                if not (entry / 'index.theme').is_file() or not (entry / 'cursors/default').exists():
                    raise ValueError(f'Incomplete icons/cursors: {entry.name}')
        for kind in (themes, icons):
            destination = data / kind.name
            destination.mkdir(exist_ok=True)
            for entry in kind.iterdir():
                target = destination / entry.name
                backup = stage / f'old-{kind.name}-{entry.name}'
                if target.exists() or target.is_symlink():
                    target.rename(backup)
                try:
                    entry.rename(target)
                except OSError:
                    if backup.exists() or backup.is_symlink():
                        backup.rename(target)
                    raise


def firefox_source(specs, cache, data):
    # Keep upstream's helper/source available for offline install and removal.
    destination = data / 'silverletter/appearance'
    destination.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination) as temporary:
        tree = source_tree('MacTahoe-gtk-theme', specs, cache, Path(temporary))
        target = destination / tree.name
        if target.exists():
            shutil.rmtree(target)
        tree.rename(target)
    return target


def install_wallpapers(specs, cache, destination):
    with tempfile.TemporaryDirectory() as temporary:
        tree = source_tree('MacTahoe-gtk-theme', specs, cache, Path(temporary))
        backgrounds = destination / 'backgrounds/MacTahoe'
        backgrounds.mkdir(parents=True, exist_ok=True)
        for name in ('MacTahoe-day.jpeg', 'MacTahoe-night.jpeg'):
            shutil.copyfile(tree / 'wallpaper' / name, backgrounds / name)
        properties = destination / 'gnome-background-properties'
        properties.mkdir(parents=True, exist_ok=True)
        xml = (tree / 'wallpaper/MacTahoe.xml').read_text()
        (properties / 'MacTahoe.xml').write_text(xml.replace('@BACKGROUNDDIR@', str(destination / 'backgrounds')))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('component', choices=('desktop', 'firefox', 'wallpapers'))
    parser.add_argument('--destination', type=Path, help='Wallpaper build destination only')
    arguments = parser.parse_args()
    cache = Path(os.environ.get('XDG_CACHE_HOME', Path.home() / '.cache')) / 'silverletter/appearance'
    data = Path(os.environ.get('XDG_DATA_HOME', Path.home() / '.local/share'))
    specs = manifest()
    if arguments.component == 'desktop':
        install_desktop(specs, cache, data)
    elif arguments.component == 'firefox':
        print(firefox_source(specs, cache, data))
    else:
        if arguments.destination is None:
            parser.error('wallpapers requires --destination')
        install_wallpapers(specs, cache, arguments.destination)


if __name__ == '__main__':
    try:
        main()
    except Exception as error:
        print(f'Appearance setup failed: {error}', file=sys.stderr)
        sys.exit(1)
