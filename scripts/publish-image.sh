#!/bin/bash
# Compress once; assign all other tags from the immutable registry manifest.
set -euo pipefail
source_image=${1:?Local image required}
registry_image=${2:?Registry image required}
read -r -a tags <<< "${3:?Space-separated tags required}"
compression=${IMAGE_COMPRESSION:-zstd:chunked}
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
for tag in "${tags[@]}"; do
    [[ "$tag" =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,127}$ ]] || {
        echo "Invalid publication tag: $tag" >&2
        exit 1
    }
done
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
started=$SECONDS
podman push --format=oci --compression-format="$compression" --force-compression \
    --digestfile "$work/digest" "$source_image" "$registry_image:${tags[0]}"
digest=$(cat "$work/digest")
[[ "$digest" =~ ^sha256:[a-f0-9]{64}$ ]]
reference="$registry_image@$digest"
skopeo inspect --raw "docker://$reference" > "$work/published.json"
python3 "$repo/scripts/verify-compression.py" "$work/published.json" "$compression"
# Check against the digest Podman actually published, not a mutable tag.
test "sha256:$(sha256sum "$work/published.json" | cut -d ' ' -f1)" = "$digest"
for tag in "${tags[@]:1}"; do
    skopeo copy --preserve-digests "docker://$reference" "docker://$registry_image:$tag"
done
# Verify the primary tag and aliases all retain the exact OCI manifest and
# zstd chunk annotations. A mismatch fails before signing can run.
for tag in "${tags[@]}"; do
    skopeo inspect --raw "docker://$registry_image:$tag" > "$work/tag.json"
    cmp "$work/published.json" "$work/tag.json"
done
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    printf 'digest=%s\n' "$digest" >> "$GITHUB_OUTPUT"
fi
if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
    python3 "$repo/scripts/verify-compression.py" "$work/published.json" "$compression" \
        >> "$GITHUB_STEP_SUMMARY"
    printf '\nPublished: `%s`\n\nTags: `%s`\n\nPush and alias verification: %ss\n' \
        "$reference" "${tags[*]}" "$((SECONDS - started))" >> "$GITHUB_STEP_SUMMARY"
fi
