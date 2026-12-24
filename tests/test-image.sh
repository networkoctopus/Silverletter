#!/bin/bash
# Inspect the final image (including after repacking), without booting it.
set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1
if [[ "${SILVERLETTER_EXPECT_PLAIN:-0}" == 1 ]]; then
    test -d /sysroot
    test -z "$(ls -A /sysroot)"
fi
python3 - <<'PY'
from pathlib import Path
import subprocess
base = set(Path('/usr/share/silverletter/base-packages.txt').read_text().splitlines())
installed = set(subprocess.check_output(['rpm', '-qa', '--qf', '%{NAME}\n'], text=True).splitlines())
missing = base - installed - {'htop', 'nvtop', 'hwloc-libs'}
assert not missing, f'Lost base RPMs: {sorted(missing)}'
assert not installed.intersection({'htop', 'nvtop', 'hwloc-libs'})
print(f'Base preservation passed: {len(base)} original package names')
PY
# Firefox is an explicit Silverletter component, independent of base defaults.
rpm -q firefox
test -x /usr/bin/firefox
(
    source /etc/os-release
    test "$NAME" = Silverletter
    test "$PRETTY_NAME" = "Silverletter $VERSION_ID (Fedora Remix)"
    test "$LOGO" = silverletter
    cmp /ctx/branding/silverletter.svg "/usr/share/icons/hicolor/scalable/apps/$LOGO.svg"
)
test -s /usr/share/pixmaps/fedora_logo_med.png
test -s /usr/share/pixmaps/fedora_whitelogo_med.png
test -s /usr/share/pixmaps/silverletter.png
test -s /usr/share/plymouth/themes/spinner/watermark.png
test "$(DCONF_PROFILE=gdm gsettings get org.gnome.login-screen logo)" = "'/usr/share/pixmaps/silverletter.png'"
fastfetch --logo none --structure os --pipe | grep -F Silverletter
/usr/lib/toshy/runtime/bin/python /ctx/toshy/check-runtime.py
/usr/lib/toshy/runtime/bin/python - <<'PY'
from xkbcommon import xkb
from pywayland import _ffi
assert xkb.Context().keymap_new_from_names()
assert _ffi.lib.wl_display_connect
print('Native XKB and Wayland binding checks passed')
PY
python3 - <<'PY'
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Vte', '3.91')
from gi.repository import Gtk, Vte
print('Setup UI imports passed')
PY
shell_version=$(rpm -q --qf '%{VERSION}' gnome-shell | cut -d. -f1)
if (( shell_version >= 51 )); then
    uuid=uupd-indicator@vyachean.github.io
else
    uuid=uupd-indicator@projectbluefin.io
fi
python3 /ctx/uupd/validate.py "/usr/share/gnome-shell/extensions/$uuid" "$uuid" "$shell_version" --check-gsettings
test -x /usr/libexec/silverletter-appearance
test -s /usr/share/backgrounds/MacTahoe/MacTahoe-day.jpeg
test ! -e /usr/share/MacTahoe-gtk-theme
for theme in MacTahoe-Light MacTahoe-Dark WhiteSur-Light WhiteSur-Dark; do
    test ! -e "/usr/share/themes/$theme"
done
for icons in MacTahoe MacTahoe-light MacTahoe-dark WhiteSur WhiteSur-light WhiteSur-dark; do
    test ! -e "/usr/share/icons/$icons"
done
if [[ -n "${SILVERLETTER_HARDWARE_PROFILE:-}" ]]; then
    bash /ctx/95-hardware-validate.sh
fi
bootc container lint
