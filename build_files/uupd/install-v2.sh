#!/bin/bash
set -euo pipefail

target=${1:?extension install directory required}
shell_version=${2:?GNOME Shell version required}
archive_sha=e2fcbb724419b61b9c55d6bee6af11406c86922283b65651a0b367030c6c71f5
manifest_sha=0dedaede1c10ab14a0fdb2a50b07386de3d6b1c3693577ae67a72a7ce3430075
release_url=https://github.com/Vyachean/uupd-indicator/releases/download/v2
temporary=$(mktemp -d)
trap 'rm -rf "$temporary"' EXIT
curl --fail --location --retry 3 "$release_url/uupd-indicator.shell-extension.zip" \
    --output "$temporary/extension.zip"
curl --fail --location --retry 3 "$release_url/release.json" \
    --output "$temporary/release.json"
printf '%s  %s\n' "$archive_sha" "$temporary/extension.zip" \
    "$manifest_sha" "$temporary/release.json" | sha256sum --check
python3 - "$temporary/release.json" "$shell_version" "$archive_sha" <<'PY'
import json, sys
manifest = json.load(open(sys.argv[1]))
assert manifest['uuid'] == 'uupd-indicator@vyachean.github.io'
assert manifest['tag'] == 'v2' and manifest['version'] == 2
assert manifest['commit'] == '6effd6c497ab7153dd41f64fd355ba8712ea63f7'
assert manifest['asset'] == 'uupd-indicator.shell-extension.zip'
assert manifest['sha256'] == sys.argv[3]
assert sys.argv[2] in manifest['shell-version']
PY
mkdir -p "$target"
unzip -q "$temporary/extension.zip" -d "$target"
