#!/bin/bash
set -ouex pipefail

# Keep only the small wallpaper pair in the image. Optional themes, icons,
# cursors and Firefox helpers are downloaded by Setup into user storage.
XDG_CACHE_HOME=/tmp/silverletter-appearance-cache \
    python3 /ctx/post-deploy-setup/appearance.py wallpapers --destination /usr/share
rm -rf /tmp/silverletter-appearance-cache

### Keep the stock Adwaita desktop appearance for new users, with dark style
# and the paired MacTahoe wallpaper. The first-run setup offers macOS-inspired styling.
mkdir -p /etc/dconf/db/local.d
cat > /etc/dconf/db/local.d/10-mactahoe-theme <<'EOF'
[org/gnome/desktop/interface]
color-scheme='prefer-dark'
gtk-theme='Adwaita-dark'
icon-theme='Adwaita'
cursor-theme='Adwaita'

[org/gnome/desktop/wm/preferences]
button-layout='appmenu:minimize,maximize,close'

[org/gnome/shell/extensions/user-theme]
name=''

[org/gnome/desktop/background]
picture-uri='file:///usr/share/backgrounds/MacTahoe/MacTahoe-day.jpeg'
picture-uri-dark='file:///usr/share/backgrounds/MacTahoe/MacTahoe-night.jpeg'
picture-options='zoom'
EOF
dconf update

### Fix Fedora's Firefox homepage default.
# Firefox 152 renders the legacy data:text/plain preference literally instead
# of extracting the intended Fedora start-page URL (RHBZ #2490879).
FIREFOX_DEFAULT_PREFS="/usr/lib64/firefox/browser/defaults/preferences/firefox-redhat-default-prefs.js"
if [[ -f "$FIREFOX_DEFAULT_PREFS" ]]; then
    sed -i \
        's#data:text/plain,browser\.startup\.homepage=https://start\.fedoraproject\.org/#https://start.fedoraproject.org/#g' \
        "$FIREFOX_DEFAULT_PREFS"
fi
