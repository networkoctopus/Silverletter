#!/bin/bash
# Run inside a disposable built image with pinned archives mounted at /archives.
set -euo pipefail
test -f /run/.containerenv || { echo 'Run this test in a disposable Podman container' >&2; exit 1; }
test "$(id -u)" = 0
useradd -m appearance-test
test_home=$(getent passwd appearance-test | cut -d: -f6)
python3 - "$test_home" <<'PY'
import json
from pathlib import Path
import shutil
import sys
specs = json.loads(Path('/usr/share/silverletter/appearance-sources.json').read_text())
cache = Path(sys.argv[1]) / '.cache/silverletter/appearance'
cache.mkdir(parents=True)
for name, spec in specs.items():
    shutil.copyfile(Path('/archives') / f'{name}.tar.gz', cache / f'{name}-{spec["revision"]}.tar.gz')
profile_root = Path(sys.argv[1]) / '.mozilla/firefox'
(profile_root / 'test.default').mkdir(parents=True)
(profile_root / 'profiles.ini').write_text('[Profile0]\nName=default\nIsRelative=1\nPath=test.default\nDefault=1\n')
PY
chown -R appearance-test:appearance-test "$test_home"
runuser -u appearance-test -- dbus-run-session -- bash -euo pipefail -c '
    export SILVERLETTER_EMBEDDED=1
    # Match the terminal provided by Setup/VTE; upstream restores its cursor.
    export TERM=xterm-256color
    # Upstream uses logname, which reports the container launcher rather than
    # this test account. Select the intended account through its supported env.
    export SUDO_USER=$(id -un)
    setup=/usr/libexec/silverletter-post-deploy-setup.sh
    run_setup() {
        if ! "$setup" "$@"; then
            cat "$HOME/.local/state/silverletter/initial-setup.log"
            exit 1
        fi
        test -f "$HOME/.config/silverletter/last-run-success"
    }
    run_setup --desktop-theme --firefox
    test "$(gsettings get org.gnome.desktop.interface gtk-theme)" = "'\''WhiteSur-Dark'\''"
    test -s "$HOME/.mozilla/firefox/test.default/chrome/userChrome.css"
    test -s "$HOME/.local/share/icons/MacTahoe/index.theme"
    test -e "$HOME/.local/share/icons/MacTahoe/cursors/default"
    run_setup --desktop-theme
    run_setup --revert-desktop-theme --remove-firefox
    test "$(gsettings get org.gnome.desktop.interface gtk-theme)" = "'\''Adwaita-dark'\''"
    test -s "$HOME/.local/share/themes/WhiteSur-Dark/gtk-3.0/gtk.css"
    test ! -f "$HOME/.config/mactahoe/.firefox-done"
    test ! -s "$HOME/.mozilla/firefox/test.default/chrome/userChrome.css"
    run_setup --firefox
    test -s "$HOME/.mozilla/firefox/test.default/chrome/userChrome.css"
    echo "Offline fresh-user appearance, repeat, reset, Firefox remove/reapply checks passed"
    '
