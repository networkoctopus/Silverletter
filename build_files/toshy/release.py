"""Resolve the latest stable Toshy release for a testing image."""
import hashlib
from pathlib import Path
import re
import subprocess
import sys
import tarfile

REPO = 'https://github.com/RedBearAK/Toshy'


def download(url, *args):
    return subprocess.check_output(['curl', '--fail', '--silent', '--show-error',
                                    '--location', '--retry', '3', url, *args])


def version(tag):
    if not re.fullmatch(r'Toshy_v[0-9]+\.[0-9]+\.[0-9]+', tag):
        raise ValueError(f'Unexpected Toshy release tag: {tag!r}')
    return tuple(map(int, tag.removeprefix('Toshy_v').split('.')))


def resolve(baseline):
    # Avoid unauthenticated REST API quotas on shared Actions runners.
    url = download(f'{REPO}/releases/latest', '--output', '/dev/null',
                   '--write-out', '%{url_effective}').decode()
    prefix = f'{REPO}/releases/tag/'
    if not url.startswith(prefix):
        raise ValueError(f'Unexpected Toshy release URL: {url!r}')
    tag = url[len(prefix):]
    if version(tag) < version(baseline['TOSHY_TAG']):
        raise ValueError(f'Outdated Toshy release: {tag!r}')

    # For annotated tags, use the peeled commit instead of the tag object.
    ref = f'refs/tags/{tag}'
    peeled = ref + '^{}'
    output = subprocess.check_output(
        ['git', 'ls-remote', '--exit-code', '--tags', f'{REPO}.git', ref, peeled], text=True)
    refs = {name: sha for sha, name in (line.split() for line in output.splitlines())}
    revision = refs.get(peeled, refs.get(ref, ''))
    if not re.fullmatch('[0-9a-f]{40}', revision):
        raise ValueError('Invalid Toshy commit')
    if tag == baseline['TOSHY_TAG'] and revision != baseline['TOSHY_REVISION']:
        raise ValueError('Toshy baseline tag moved')
    return tag, revision


def fetch(archive, baseline):
    tag, revision = resolve(baseline)
    download(f'https://codeload.github.com/RedBearAK/Toshy/tar.gz/{revision}', '--output', archive)
    with tarfile.open(archive) as source:
        if source.pax_headers.get('comment') != revision:
            raise ValueError('Unexpected commit in Toshy archive')
    with open(archive, 'rb') as stream:
        digest = hashlib.file_digest(stream, 'sha256').hexdigest()
    if tag == baseline['TOSHY_TAG'] and digest != baseline['TOSHY_ARCHIVE_SHA256']:
        raise ValueError('Toshy baseline checksum mismatch')
    return tag, revision, digest


if __name__ == '__main__':
    lines = Path(__file__).with_name('version.env').read_text().splitlines()
    baseline = dict(line.split('=', 1) for line in lines if line and not line.startswith('#'))
    print(*fetch(sys.argv[1], baseline))
