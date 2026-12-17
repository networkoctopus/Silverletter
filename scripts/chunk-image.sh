#!/bin/bash
# Use the built Fedora image as the tool environment on Ubuntu runners too.
# Reserve one of 256 OCI layers for OSTree metadata. rpm-ostree packs the rest.
set -euo pipefail
chunk_script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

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
    rpm-ostree compose build-chunked-oci --bootc --format-version=2 --max-layers=255 \
        --from=localhost/silverletter-chunk-input:latest \
        --output=oci:/work/chunked \
        "${previous_args[@]}"
    '
import_oci_image "$work/chunked" "$output_image"

# Repacking must preserve the image's bootc identity, metadata and runtime
# configuration, including its hardware profile. Compare, do not reconstruct.
podman image inspect "$source_image" "$output_image" > "$work/images.json"
python3 "$chunk_script_dir/verify-repacked-image.py" "$work/images.json"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
