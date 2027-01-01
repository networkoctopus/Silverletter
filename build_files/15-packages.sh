#!/bin/bash
set -ouex pipefail

test -s /tmp/silverletter-base-packages

### Enable ublue-os/packages COPR for any packages that come from there
dnf5 -y copr enable ublue-os/packages

### Remove a few packages that are not needed in the container
# These are the only user-requested exceptions to base RPM preservation.
dnf5 --setopt=clean_requirements_on_remove=False remove -y htop nvtop hwloc-libs

### Install packages from packages.yml
dnf5 install -y yq && \
    yq eval 'del(.image_build_deps) | .[][]' /ctx/packages.yml | xargs dnf5 install -y --skip-unavailable

# These are required for Toshy's dependency build and interactive setup logging.
# Do not silently ship an image without them when using --skip-unavailable.
rpm -q firefox wayland-protocols-devel util-linux-script
   
### ── GNOME Shell extensions (system-wide) ──
GNOME_VERSION=$(rpm -q --queryformat '%{VERSION}' gnome-shell | cut -d. -f1)
EXTENSIONS_DIR="/usr/share/gnome-shell/extensions"
mkdir -p "$EXTENSIONS_DIR"

install_extension() {
    local ext_id="$1"
    local uuid="$2"

    echo "Installing extension $uuid (ID: $ext_id) for GNOME ${GNOME_VERSION}..."

    local version_tag
    version_tag=$(curl -sf "https://extensions.gnome.org/extension-info/?pk=${ext_id}&shell_version=${GNOME_VERSION}" \
        | python3 -c 'import sys,json; print(json.load(sys.stdin)["version_tag"])')

    local tmpdir
    tmpdir=$(mktemp -d)
    curl -sL "https://extensions.gnome.org/download-extension/${uuid}.shell-extension.zip?version_tag=${version_tag}" \
        -o "$tmpdir/ext.zip"
    unzip -q "$tmpdir/ext.zip" -d "${EXTENSIONS_DIR}/${uuid}"
    rm -rf "$tmpdir"

    echo "Done: $uuid"
}

install_github_extension() {
    local repo="$1"
    local ref="$2"
    local uuid="$3"
    local source_folder="${4:-$uuid}"

    echo "Installing extension $uuid from $repo ($ref)..."

    local tmpdir
    tmpdir=$(mktemp -d)
    curl -fsSL "https://github.com/${repo}/archive/${ref}.tar.gz" \
        -o "$tmpdir/source.tar.gz"
    tar -xzf "$tmpdir/source.tar.gz" -C "$tmpdir"

    local source_dir
    source_dir=$(find "$tmpdir" -type d -name "$source_folder" -print -quit)
    test -n "$source_dir"
    # Upstream may rename its extension ID without renaming its source folder.
    # GNOME requires the installed folder name to match metadata.json's UUID.
    python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["uuid"] == sys.argv[1], "Extension UUID mismatch"; assert sys.argv[2] in d["shell-version"], "Unsupported GNOME Shell version"' \
        "$uuid" "$GNOME_VERSION" < "$source_dir/metadata.json"
    mkdir -p "${EXTENSIONS_DIR}/${uuid}"
    cp -a "$source_dir/." "${EXTENSIONS_DIR}/${uuid}/"
    rm -rf "$tmpdir"

    echo "Done: $uuid"
}

install_extension 615  "appindicatorsupport@rgcjonas.gmail.com"
install_extension 5060 "xremap@k0kubun.com"
install_extension 1460 "Vitals@CoreCoding.com"
install_extension 19   "user-theme@gnome-shell-extensions.gcampax.github.com"
install_extension 307  "dash-to-dock@micxgx.gmail.com"
# Keep the GNOME 49/50 (Asahi Fedora 44) implementation separate from the
# renamed GNOME 51 implementation. Immutable refs avoid silently changing IDs
# or supported Shell versions on a later image rebuild.
case "$GNOME_VERSION" in
    51)
        UUPD_UUID=uupd-indicator@vyachean.github.io
        bash /ctx/uupd/install-v2.sh "${EXTENSIONS_DIR}/${UUPD_UUID}" "$GNOME_VERSION"
        ;;
    *)
        UUPD_REF=da457f74b3f50c19a574976e11c8926b63edef88
        UUPD_UUID=uupd-indicator@projectbluefin.io
        install_github_extension "Vyachean/uupd-indicator" "$UUPD_REF" "$UUPD_UUID" \
            "uupd-indicator@projectbluefin.io"
        ;;
esac

# Fix permissions so all users can read extensions
chmod -R a+rX /usr/share/gnome-shell/extensions/

# Compile GSettings schemas for extensions that need it
for schema_dir in /usr/share/gnome-shell/extensions/*/schemas; do
    if ls "$schema_dir"/*.gschema.xml &>/dev/null; then
        echo "Compiling schemas in $schema_dir"
        glib-compile-schemas "$schema_dir"
    fi
done

# A metadata-only source copy is not a usable extension. Check the actual
# JavaScript entrypoints/imports and load the compiled settings schema.
python3 /ctx/uupd/validate.py "${EXTENSIONS_DIR}/${UUPD_UUID}" "$UUPD_UUID" \
    "$GNOME_VERSION" --check-gsettings

# GNOME Tweaks looks up the User Themes schema globally before exposing its
# Shell theme selector. The extension itself can use its bundled schema, but
# Tweaks cannot discover it there.
install -Dm644 \
    "$EXTENSIONS_DIR/user-theme@gnome-shell-extensions.gcampax.github.com/schemas/org.gnome.shell.extensions.user-theme.gschema.xml" \
    /usr/share/glib-2.0/schemas/org.gnome.shell.extensions.user-theme.gschema.xml
glib-compile-schemas /usr/share/glib-2.0/schemas

### ── Enable extensions system-wide via dconf ──
mkdir -p /etc/dconf/profile /etc/dconf/db/local.d
printf 'user-db:user\nsystem-db:local\n' > /etc/dconf/profile/user

cat > /etc/dconf/db/local.d/00-extensions << EOF
[org/gnome/shell]
enabled-extensions=['appindicatorsupport@rgcjonas.gmail.com', 'xremap@k0kubun.com', 'Vitals@CoreCoding.com', 'user-theme@gnome-shell-extensions.gcampax.github.com', 'dash-to-dock@micxgx.gmail.com', '${UUPD_UUID}']
disable-user-extensions=false

[org/gnome/shell/extensions/uupd-indicator]
visibility-mode='auto'
show-reboot-required=true

[org/gnome/shell/extensions/dash-to-dock]
transparency-mode='DYNAMIC'
EOF

# The Intel MacBooks send these media keys without holding Fn.
case "${SILVERLETTER_HARDWARE_PROFILE:-}" in
    macbookair7|macbook9)
        cat > /etc/dconf/db/local.d/20-macbook-keybindings <<'EOF'
[org/gnome/shell/keybindings]
toggle-overview=['XF86LaunchA']
toggle-application-view=['<Super>a', 'XF86LaunchB']
EOF
        ;;
esac

dconf update
