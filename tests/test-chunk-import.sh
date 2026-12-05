#!/bin/bash
# Exercise the real OCI handoff on the runner before building the full OS.
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
source "$repo/scripts/chunk-image.sh"
fixture_dir=$(mktemp -d "${TMPDIR:-/var/tmp}/silverletter-import-check.XXXXXX")
fixture_image="localhost/silverletter-import-check-$$"
cleanup() {
    podman image rm "$fixture_image:imported" "$fixture_image:source" >/dev/null 2>&1 || true
    podman unshare rm -rf "$fixture_dir"
}
trap cleanup EXIT
cat > "$fixture_dir/Containerfile" <<'EOF'
FROM scratch
COPY marker /marker
LABEL containers.bootc=1 org.opencontainers.image.revision=import-check
ENV SILVERLETTER_HARDWARE_PROFILE=fixture
EOF
printf '%s\n' 'OCI import fixture' > "$fixture_dir/marker"
podman build --pull=never --layers=false --format oci \
    -t "$fixture_image:source" "$fixture_dir"
podman save --format oci-dir \
    --output "$fixture_dir/chunked" "$fixture_image:source"
python3 - "$fixture_dir/chunked" <<'PY'
import json
from pathlib import Path
import sys
layout = Path(sys.argv[1])
index = json.loads((layout / 'index.json').read_text())
algorithm, digest = index['manifests'][0]['digest'].split(':')
manifest = json.loads((layout / 'blobs' / algorithm / digest).read_text())
assert manifest['layers'] and all(layer['mediaType'].endswith('+gzip') for layer in manifest['layers'])
PY
import_oci_image "$fixture_dir/chunked" "$fixture_image:imported"
# An identical config digest covers labels, environment, architecture, and
# uncompressed layer identities, without having to reconstruct any of them.
test "$(podman image inspect --format '{{.Id}}' "$fixture_image:source")" = \
    "$(podman image inspect --format '{{.Id}}' "$fixture_image:imported")"
echo 'OCI import preserved complete image configuration and layer identity'
