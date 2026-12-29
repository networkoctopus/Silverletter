#!/bin/bash
set -euo pipefail

TOSHY_SOURCE=/usr/share/silverletter/toshy/source
TOSHY_RUNTIME=/usr/lib/toshy/runtime
archive=$(mktemp)
# Scheduled jobs use main's workflow with a testing checkout. Resolve here
# so manual and scheduled testing builds use the same upstream branch.
release=$(python3 /ctx/toshy/release.py "$archive")
read -r _ TOSHY_REVISION _ <<< "$release"
echo "Building Toshy $release"
mkdir -p "$TOSHY_SOURCE"
tar -xzf "$archive" --strip-components=1 -C "$TOSHY_SOURCE"
rm "$archive"
patch --batch --fuzz=0 -d "$TOSHY_SOURCE" -p1 < /ctx/toshy/image-integration.patch
# Deskflow support is opt-in. Check the command and helper are packaged.
test -x "$TOSHY_SOURCE/app/scripts/bin/toshy-remote-keys.sh"
test -s "$TOSHY_SOURCE/app/remotekeys/remotekeys.py"
test -s "$TOSHY_SOURCE/app/systemd-user-service-units/toshy-remote-keys.service"
install -m755 /ctx/toshy/reinstall.sh "$TOSHY_SOURCE/app/scripts/bin/toshy-reinstall.sh"
printf '%s\n' "$release" > /usr/share/silverletter/toshy/release
printf '%s\n' "$TOSHY_REVISION" > /usr/share/silverletter/toshy/revision
install -m644 /ctx/toshy/constraints.txt /usr/share/silverletter/toshy/constraints.txt

# The fixed /usr path follows the deployment, so upgrades and rollbacks use
# the interpreter and compiled modules built for that image, not an old home venv.
python3 -m venv --copies "$TOSHY_RUNTIME"
export PIP_DISABLE_PIP_VERSION_CHECK=1 PYTHONDONTWRITEBYTECODE=1
export C_INCLUDE_PATH="/usr/include/libxkbcommon:/usr/include/wayland${C_INCLUDE_PATH:+:$C_INCLUDE_PATH}"
"$TOSHY_RUNTIME/bin/python" -m pip install --no-cache-dir --upgrade \
    -c /usr/share/silverletter/toshy/constraints.txt pip setuptools wheel
python3 /ctx/toshy/requirements.py "$TOSHY_SOURCE/setup_toshy.py" \
    > /usr/share/silverletter/toshy/requirements.txt
"$TOSHY_RUNTIME/bin/python" -m pip install --no-cache-dir \
    -c /usr/share/silverletter/toshy/constraints.txt \
    -r /usr/share/silverletter/toshy/requirements.txt \
    "$TOSHY_SOURCE/vendors/xwaykeyz-main"
"$TOSHY_RUNTIME/bin/python" /ctx/toshy/check-runtime.py
"$TOSHY_RUNTIME/bin/xwaykeyz" --version
"$TOSHY_RUNTIME/bin/python" -m pip freeze --all \
    > /usr/share/silverletter/toshy/installed-packages.txt

install -Dm755 /ctx/toshy/user-setup.py /usr/libexec/silverletter-toshy-user-setup
install -Dm644 /ctx/toshy/70-toshy-keymapper-input.rules \
    /usr/lib/udev/rules.d/70-toshy-keymapper-input.rules
install -Dm644 /ctx/toshy/90-toshy.quirks /usr/share/libinput/90-toshy.quirks
mkdir -p /usr/lib/modules-load.d /usr/lib/sysusers.d
printf 'uinput\n' > /usr/lib/modules-load.d/toshy.conf
printf 'g input -\n' > /usr/lib/sysusers.d/toshy.conf
