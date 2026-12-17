#!/bin/bash
# Compare stock Chunkah with the native rechunker; never run it on the host OS.
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
source "$repo/scripts/chunk-image.sh"
source_image=${1:?Local source image required}
output_image=${2:?Local output image required}
# v0.7.1, multi-architecture index (amd64 and arm64). No floating tool image.
chunkah=quay.io/coreos/chunkah:v0.7.1@sha256:71e593421c5de7dcc7c8c5c50e98d3bac572055a76f399f61a491d123c20a523
work=$(mktemp -d "${TMPDIR:-/var/tmp}/silverletter-chunkah.XXXXXX")
trap 'podman unshare rm -rf "$work"' EXIT
podman image inspect "$source_image" > "$work/source.json"
podman pull "$chunkah"
# Follow upstream's image-mount flow, using an OCI directory instead of piping
# a large archive. Use the 256-layer limit used by Bazzite and Aurora;
# compression and thread count retain upstream defaults.
# An OSTree-derived base must become a plain bootc image: prune only embedded
# /sysroot data and remove its two commit-identifying labels, per upstream docs.
# Podman 4.9 defaults image mounts to read-only and rejects ro=true.
podman run --rm --network=none --read-only --tmpfs /tmp \
    --security-opt label=disable \
    --mount "type=image,src=$source_image,destination=/chunkah" \
    --volume "$work:/work" "$chunkah" build \
    --config /work/source.json --max-layers 256 --prune /sysroot/ \
    --label ostree.commit- --label ostree.final-diffid- \
    --output oci:/work/chunked
import_oci_image "$work/chunked" "$output_image"
podman image inspect "$source_image" "$output_image" > "$work/images.json"
python3 "$repo/scripts/verify-repacked-image.py" "$work/images.json" --plain
