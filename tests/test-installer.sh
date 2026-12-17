#!/bin/bash
# Run only against the temporary live environment on the GitHub runner.
set -euo pipefail
rpm -q anaconda-live dracut-live livesys-scripts grub2-efi-x64-cdboot
test -x /usr/bin/liveinst || test -x /usr/sbin/liveinst
test -f /boot/efi/EFI/BOOT/BOOTX64.EFI
test -f /boot/efi/EFI/fedora/gcdx64.efi
test -d /usr/lib/grub/i386-pc
systemctl is-enabled --quiet livesys.service livesys-late.service
test "$(systemctl is-enabled uupd.timer)" = masked
test "$(systemctl --global is-enabled silverletter-post-deploy-setup.service)" = masked
kernel=$(rpm -q --qf '%{evr}.%{arch}' kernel-core)
test -s "/usr/lib/modules/$kernel/vmlinuz"
lsinitrd -m "/usr/lib/modules/$kernel/initramfs.img" > /tmp/installer-modules.txt
grep -Fxq dmsquash-live /tmp/installer-modules.txt
grep -Fxq dmsquash-live-autooverlay /tmp/installer-modules.txt
python3 - <<'PY'
import json
from pathlib import Path
import subprocess
kernel = subprocess.check_output(
    ['rpm', '-q', '--qf', '%{evr}.%{arch}', 'kernel-core'], text=True
).strip()
modules = Path('/usr/lib/modules')
for name in ('vmlinuz', 'initramfs.img'):
    assert list(modules.glob(f'*/{name}')) == [modules / kernel / name], \
        f'Titanoboa requires exactly one {name}, matching the installed kernel'
meta = json.loads(Path('/usr/share/silverletter/installer/payload.json').read_text())
actual = subprocess.check_output(
    ['podman', 'image', 'inspect', '--format', '{{.Id}}', meta['reference']], text=True
).strip()
assert actual.removeprefix('sha256:') == meta['id'].removeprefix('sha256:'), 'Embedded payload differs from the original production image'
config = json.loads(Path('/usr/lib/bootc-image-builder/iso.yaml').read_text())
ks = Path('/usr/share/anaconda/interactive-defaults.ks').read_text()
assert f"--source-imgref=containers-storage:{meta['reference']}" in ks
assert f"--target-imgref={meta['reference']}" in ks
assert not any(word in ks for word in ('clearpart', 'zerombr', 'autopart'))
for entry in config['grub2']['entries']:
    assert f"root=live:CDLABEL={config['label']}" in entry['linux']
    assert ('acpi_osi=!Darwin' in entry['linux']) == (meta['profile'] == 'macbookair7')
print('Live boot configuration and unchanged production payload verified')
PY
if [[ "$SILVERLETTER_HARDWARE_PROFILE" == macbook9 ]]; then
    lsinitrd "/usr/lib/modules/$kernel/initramfs.img" > /tmp/installer-initramfs.txt
    grep -q '/applespi\.ko' /tmp/installer-initramfs.txt
    grep -q '/updates/snd-hda-codec-cs420x\.ko' /tmp/installer-initramfs.txt
fi
