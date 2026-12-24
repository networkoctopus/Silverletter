#!/bin/bash
set -euo pipefail

# Linux accepts concatenated initramfs archives. Keep the vendor archive intact
# and align the additional newc header to a four-byte boundary.
cd /
watermark=usr/share/plymouth/themes/spinner/watermark.png
test -s "$watermark"
images=(usr/lib/modules/*/initramfs.img)
for image in "${images[@]}"; do
    test -s "$image"
    size=$(stat -Lc %s "$image")
    head -c "$(( (4 - size % 4) % 4 ))" /dev/zero >> "$image"
    printf '%s\n' "$watermark" | cpio --quiet --reproducible -o -H newc >> "$image"
done
