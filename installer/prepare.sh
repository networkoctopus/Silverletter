#!/bin/bash
set -euo pipefail

: "${INSTALL_IMAGE_PAYLOAD:?}"
: "${PAYLOAD_IMAGE_ID:?}"
case "${SILVERLETTER_HARDWARE_PROFILE:?}" in
    macbookair7|macbook9) ;;
    *) echo 'Only Intel installer profiles are supported' >&2; exit 1 ;;
esac
kernel=$(rpm -q --qf '%{evr}.%{arch}' kernel-core)
# Preserve the production kernel and its matching custom modules.
dnf5 install -y --exclude='kernel*' \
    anaconda-live dracut-live livesys-scripts grub2-efi-x64-cdboot \
    libblockdev-btrfs libblockdev-lvm libblockdev-dm udisks2-btrfs firefox
test "$(rpm -q --qf '%{evr}.%{arch}' kernel-core)" = "$kernel"
mkdir -p "$(realpath /root)" /var/lib/rpm-state

# Import an OCI archive from the runner into this image's private store.
# This avoids sharing a Podman database between the Ubuntu and Fedora versions.
podman load --storage-opt additionalimagestore='' --input /ctx/payload.ociarchive
# OCI archive readers may differ in whether they restore the source tag.
podman tag "$PAYLOAD_IMAGE_ID" "$INSTALL_IMAGE_PAYLOAD"
loaded_id=$(podman image inspect --format '{{.Id}}' "$INSTALL_IMAGE_PAYLOAD")
test "${loaded_id#sha256:}" = "${PAYLOAD_IMAGE_ID#sha256:}"

# The base can retain boot files for an older kernel. Titanoboa copies these
# using wildcards, so expose only the installed kernel in this live environment.
INSTALLER_KERNEL="$kernel" python3 /ctx/configure.py
install -Dm644 /ctx/anaconda.conf /etc/anaconda/profile.d/silverletter.conf

# Support the squashfs live root and writable overlay while retaining all
# existing Mac driver inclusions. Lift filesystem omissions only in this image.
python3 - <<'PY'
from pathlib import Path
p = Path('/usr/lib/dracut/dracut.conf.d/99-silverletter.conf')
s = p.read_text()
s = s.replace(' btrfs ', ' ').replace(' qemu ', ' ')
p.write_text(s)
PY
DRACUT_NO_XATTR=1 dracut --force --reproducible --no-hostonly \
    --add 'dmsquash-live dmsquash-live-autooverlay' \
    --add-drivers 'squashfs loop overlay usb_storage uas' \
    "/usr/lib/modules/$kernel/initramfs.img" "$kernel"

sed -i 's/^livesys_session=.*/livesys_session=gnome/' /etc/sysconfig/livesys
systemctl enable livesys.service livesys-late.service
systemctl mask uupd.timer rpm-ostreed-automatic.timer bootloader-update.service \
    flatpak-add-fedora-repos.service
systemctl --global mask silverletter-post-deploy-setup.service

# Stage EFI binaries from packaged files, independent of the runner's /boot.
mkdir -p /boot/efi/EFI
for tree in /usr/lib/efi/*/*/EFI; do
    test -d "$tree" || continue
    cp -a "$tree/." /boot/efi/EFI/
done
test -f /boot/efi/EFI/BOOT/BOOTX64.EFI
test -f /boot/efi/EFI/fedora/gcdx64.efi
# Match the removable-media GRUB setup used by the upstream installer.
cp /boot/efi/EFI/fedora/grubx64.efi /boot/efi/EFI/BOOT/fbx64.efi

# Anaconda must create its install target below a real directory.
if [[ -L /mnt ]]; then
    rm /mnt
fi
mkdir -p /mnt
dnf5 clean all
