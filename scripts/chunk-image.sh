#!/bin/bash
# Use the built Fedora image as the tool environment on Ubuntu runners too.
# No custom layer assignments: rpm-ostree selects its default package chunks.
set -euo pipefail

import_oci_image() {
    local layout=${1:?Missing OCI layout} image=${2:?Missing output image} imported_image
    # Ubuntu permits Podman's user namespace handling but can block host
    # Skopeo's containers-storage transport through AppArmor.
    imported_image=$(podman pull --quiet "oci:$layout")
    podman tag "$imported_image" "$image"
}

main() {
source_image=${1:?Usage: chunk-image.sh SOURCE_IMAGE OUTPUT_IMAGE [PREVIOUS_REGISTRY_REF]}
output_image=${2:?Missing output image}
previous=${3:-}
# These are multi-gigabyte images; /tmp may be a small RAM filesystem on bootc.
work=$(mktemp -d "${TMPDIR:-/var/tmp}/silverletter-chunk.XXXXXX")
trap 'podman unshare rm -rf "$work"' EXIT
mkdir "$work/storage" "$work/tmp"

# An OCI archive avoids coupling the tool container to the runner's storage
# configuration, UID, or Podman database. Its own storage is disposable.
# This is a local handoff, so avoid compressing all base layers just to unpack
# them again. The native tool still creates normal gzip publication layers.
podman save --uncompressed --format oci-archive --output "$work/input.ociarchive" "$source_image"
podman run --rm --privileged --security-opt label=disable \
    --volume "$work:/work" --env "PREVIOUS=$previous" \
    --volume "$work/storage:/var/lib/containers/storage" \
    --volume "$work/tmp:/var/tmp" \
    --entrypoint /bin/bash "$source_image" -euo pipefail -c '
    skopeo copy oci-archive:/work/input.ociarchive containers-storage:localhost/silverletter-chunk-input:latest
    rm /work/input.ociarchive
    # The source provides any available base packing plan on the first build.
    # Checking it also avoids probing a not-yet-created OCI output directory.
    previous_args=(--previous-build containers-storage:localhost/silverletter-chunk-input:latest)
    if [[ -n "$PREVIOUS" ]]; then
        previous_args=(--previous-build "docker://$PREVIOUS")
    fi
    rpm-ostree compose build-chunked-oci --bootc --format-version=2 \
        --from=localhost/silverletter-chunk-input:latest \
        --output=oci:/work/chunked \
        "${previous_args[@]}"
    '
import_oci_image "$work/chunked" "$output_image"

# Repacking must preserve the image's bootc identity, metadata and runtime
# configuration, including its hardware profile. Compare, do not reconstruct.
podman image inspect "$source_image" "$output_image" > "$work/images.json"
python3 - "$work/images.json" <<'PY'
import json
import sys
source, output = json.load(open(sys.argv[1]))
for key in ('Architecture', 'Os'):
    if source[key] != output[key]:
        raise SystemExit(f'Chunking changed {key}')
for key in ('Env', 'Cmd', 'Entrypoint', 'User', 'WorkingDir'):
    if source['Config'].get(key) != output['Config'].get(key):
        raise SystemExit(f'Chunking changed container config: {key}')
for key, value in source['Config'].get('Labels', {}).items():
    if key.startswith('ostree.'):
        continue  # Native repacking generates a new commit and layer metadata.
    if output['Config'].get('Labels', {}).get(key) != value:
        raise SystemExit(f'Chunking lost image label: {key}')
print(f'Chunked image verified: {len(output["RootFS"]["Layers"])} layers')
PY
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
