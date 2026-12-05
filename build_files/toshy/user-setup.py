#!/usr/bin/python3
"""Activate the image's Toshy runtime using upstream's user-files-only installer."""
import argparse
import grp
import os
from pathlib import Path
import pwd
import shutil
import subprocess
import tempfile

SOURCE = Path('/usr/share/silverletter/toshy/source')
RUNTIME = Path('/usr/lib/toshy/runtime')


def prepare_user(home, state, runtime):
    """Back up settings and set aside the old venv; do not delete user data."""
    config = home / '.config/toshy'
    link = state / 'toshy/runtime'
    if config.is_symlink():
        raise RuntimeError('Toshy config is a symlink; migrate it manually before enabling')
    if link.exists() and not link.is_symlink():
        raise RuntimeError('An external Toshy runtime directory already exists; refusing to replace it')
    backup_root = state / 'silverletter'
    backup_root.mkdir(parents=True, exist_ok=True)
    backup = Path(tempfile.mkdtemp(prefix='toshy-setup-', dir=backup_root))
    if config.exists():
        shutil.copytree(config, backup / 'config', ignore=shutil.ignore_patterns('.venv'))
    previous_link = os.readlink(link) if link.is_symlink() else None
    if previous_link is not None:
        (backup / 'previous-runtime-link').write_text(previous_link)
    try:
        venv = config / '.venv'
        if venv.exists() or venv.is_symlink():
            venv.rename(backup / 'legacy-venv')
        link.parent.mkdir(parents=True, exist_ok=True)
        if link.is_symlink():
            link.unlink()
        link.symlink_to(runtime)
    except Exception:
        restore_user(home, state, backup, previous_link)
        raise
    print(f'Toshy settings backup: {backup}', flush=True)
    return backup, previous_link


def restore_user(home, state, backup, previous_link):
    config = home / '.config/toshy'
    if config.exists():
        config.rename(backup / 'failed-config')
    if (backup / 'config').exists():
        shutil.copytree(backup / 'config', config)
    if (backup / 'legacy-venv').exists() or (backup / 'legacy-venv').is_symlink():
        config.mkdir(parents=True, exist_ok=True)
        (backup / 'legacy-venv').rename(config / '.venv')
    link = state / 'toshy/runtime'
    if link.is_symlink():
        link.unlink()
    if previous_link is not None:
        link.symlink_to(previous_link)
    print('Previous Toshy configuration restored after installation failure.', flush=True)


def ensure_input_group():
    username = pwd.getpwuid(os.getuid()).pw_name
    group = grp.getgrnam('input')
    configured = username in group.gr_mem or group.gr_gid == os.getgid()
    if not configured:
        print('Enabling input access for this user; sudo may request your password.', flush=True)
        # On Atomic desktops input may only exist in /usr/lib/group. Copy its
        # NSS entry to the writable group file before changing membership.
        subprocess.run([
            'sudo', '/bin/sh', '-eu', '-c',
            'if ! grep -q "^input:" /etc/group; then '
            'getent group input >> /etc/group; fi; '
            'usermod --append --groups input "$1"',
            'silverletter-toshy-input', username,
        ], check=True)
    return group.gr_gid not in [os.getgid(), *os.getgroups()]


def stop_existing(home, environment):
    for command in ['toshy-services-stop', 'toshy-config-stop']:
        path = home / '.local/bin' / command
        if path.is_file() and os.access(path, os.X_OK):
            subprocess.run([str(path)], env=environment, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['install', 'remove'])
    args = parser.parse_args()
    if os.getuid() == 0:
        raise SystemExit('Run Toshy setup as your desktop user, not root')
    home = Path.home()
    state = Path(os.environ.get('XDG_STATE_HOME') or home / '.local/state')
    python = RUNTIME / 'bin/python'
    environment = dict(os.environ, TOSHY_RUNTIME_DIR=str(RUNTIME), PYTHONDONTWRITEBYTECODE='1')
    # Fail before touching settings if the deployment's runtime cannot execute.
    subprocess.run([str(python), '-c', 'import dbus, gi, evdev, xwaykeyz.config_api'],
                   env=environment, check=True)
    if args.action == 'install':
        relogin = ensure_input_group()
        stop_existing(home, environment)
        backup, previous_link = prepare_user(home, state, RUNTIME)
    else:
        backup = None
        relogin = False
    try:
        # Upstream expects a writable source tree for its temporary setup files.
        with tempfile.TemporaryDirectory(prefix='silverletter-toshy-') as temporary:
            source = Path(temporary) / 'source'
            shutil.copytree(SOURCE, source)
            command = 'install-user-files' if args.action == 'install' else 'uninstall'
            subprocess.run([str(python), './setup_toshy.py', command], cwd=source,
                           env=environment, check=True)
        if args.action == 'install':
            if not (home / '.local/bin/toshy-services-status').is_file():
                raise RuntimeError('Toshy installer did not create its commands')
            if not (home / '.config/toshy/toshy_config.py').is_file():
                raise RuntimeError('Toshy installer did not create its configuration')
            if not (home / '.config/systemd/user/toshy-config.service').is_file():
                raise RuntimeError('Toshy installer did not create its user services')
            revision_dir = home / '.config/silverletter'
            revision_dir.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(SOURCE.parent / 'revision', revision_dir / 'toshy-revision')
    except Exception:
        if backup is not None:
            restore_user(home, state, backup, previous_link)
        raise
    if relogin:
        print('Log out and back in, or reboot, to activate your new input-group membership.', flush=True)


if __name__ == '__main__':
    main()
