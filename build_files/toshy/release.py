"""Fetch the current Toshy main commit for Deskflow testing."""
import hashlib
import re
import subprocess
import sys
import tarfile

REPO = 'https://github.com/RedBearAK/Toshy'
REF = 'refs/heads/main'


def resolve():
    # Resolve once so a branch update cannot change the archive mid-build.
    output = subprocess.check_output(
        ['git', 'ls-remote', '--exit-code', '--heads', f'{REPO}.git', REF], text=True)
    match = re.fullmatch(r'([0-9a-f]{40})\t' + re.escape(REF) + r'\n?', output)
    if not match:
        raise ValueError('Unexpected Toshy main branch response')
    return match.group(1)


def fetch(archive):
    revision = resolve()
    subprocess.run(['curl', '--fail', '--silent', '--show-error', '--location', '--retry', '3',
                    f'https://codeload.github.com/RedBearAK/Toshy/tar.gz/{revision}',
                    '--output', archive], check=True)
    with tarfile.open(archive) as source:
        if source.pax_headers.get('comment') != revision:
            raise ValueError('Unexpected commit in Toshy archive')
    with open(archive, 'rb') as stream:
        digest = hashlib.file_digest(stream, 'sha256').hexdigest()
    return 'main', revision, digest


if __name__ == '__main__':
    print(*fetch(sys.argv[1]))
