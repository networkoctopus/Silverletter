#!/bin/bash
set -eoux pipefail

profile="${SILVERLETTER_HARDWARE_PROFILE:?hardware profile is required}"
kernel_version="$(rpm -q --queryformat='%{evr}.%{arch}' kernel-core)"
initramfs="/lib/modules/${kernel_version}/initramfs.img"

test -x /usr/libexec/silverletter-model
test -s "$initramfs"
test -x /usr/lib/systemd/scripts/fix-sleep.sh
systemctl is-enabled --quiet fix-sleep.service

test "$(gsettings get org.gnome.shell.keybindings toggle-overview)" = "['XF86LaunchA']"
test "$(gsettings get org.gnome.shell.keybindings toggle-application-view)" = "['<Super>a', 'XF86LaunchB']"

case "$profile" in
    macbookair7)
        test ! -x /usr/libexec/macbook9-lid-wake
        test ! -s /usr/lib/systemd/system/systemd-suspend.service.d/50-silverletter-lid-wake.conf
        test -x /usr/bin/power-audit.sh
        command -v turbostat >/dev/null
        test -z "$(modinfo -k "$kernel_version" -F silverletter_bt_fix bluetooth)"
        rpm -q broadcom-wl
        test -f /usr/lib/modprobe.d/broadcom-wl-blacklist.conf
        test -f /usr/lib/bootc/kargs.d/silverletter.toml
        test -f /usr/lib/bootc/kargs.d/silverletter-thunderbolt.toml
        test -x /usr/libexec/tb-powerdown.sh
        systemctl is-enabled --quiet mbpfan.service
        ;;
    macbook9)
        test -x /usr/libexec/macbook9-lid-wake
        test -s /usr/lib/systemd/system/systemd-suspend.service.d/50-silverletter-lid-wake.conf
        ! rpm -q broadcom-wl
        test ! -e /usr/lib/modprobe.d/broadcom-wl-blacklist.conf
        test ! -e /usr/lib/bootc/kargs.d/silverletter.toml
        test ! -e /usr/lib/bootc/kargs.d/silverletter-thunderbolt.toml
        test ! -e /usr/lib/modprobe.d/thunderbolt-blacklist.conf
        test ! -e /usr/lib/udev/rules.d/99-thunderbolt-pm.rules
        test ! -e /usr/libexec/tb-powerdown.sh
        test ! -e /usr/libexec/silverletter-thunderbolt-control
        test ! -e /usr/share/gnome-shell/extensions/thunderbolt@silverletter.local
        test ! -e /usr/lib/systemd/system/mbpfan.service

        compgen -G "/lib/modules/${kernel_version}/kernel/drivers/input/keyboard/applespi.ko*"
        compgen -G "/lib/modules/${kernel_version}/kernel/drivers/spi/spi-pxa2xx-platform.ko*"
        compgen -G "/lib/modules/${kernel_version}/kernel/drivers/net/wireless/broadcom/brcm80211/brcmfmac/brcmfmac.ko*"
        compgen -G "/lib/modules/${kernel_version}/kernel/drivers/net/wireless/broadcom/brcm80211/brcmfmac/wcc/brcmfmac-wcc.ko*"
        compgen -G '/usr/lib/firmware/brcm/brcmfmac4350c2-pcie.bin*'
        test "$(modinfo -k "$kernel_version" -n snd_hda_codec_cs420x)" = \
            "/lib/modules/${kernel_version}/updates/snd-hda-codec-cs420x.ko"
        test "$(modinfo -k "$kernel_version" -F silverletter_audio_fix snd_hda_codec_cs420x)" = \
            weegee-20261119.01-v1
        test "$(modinfo -k "$kernel_version" -F silverletter_audio_source snd_hda_codec_cs420x)" = \
            3a404c2a89edc7a16c431419b6f0bdd508db358f
        test ! -e /usr/share/wireplumber/wireplumber.conf.d/51-macbook-cs4208-softvol.conf
        test -s /usr/share/wireplumber/wireplumber.conf.d/51-macbook91-cs4208.conf
        test -s /usr/share/macbook91-cs4208/acp/macbook91-cs4208.conf
        test -s /usr/share/macbook91-cs4208/acp/macbook91-output-speaker.conf
        grep -Fxq 'paths-output = /usr/share/macbook91-cs4208/acp/macbook91-output-speaker' \
            /usr/share/macbook91-cs4208/acp/macbook91-cs4208.conf
        test -s /usr/share/licenses/macbook91-cs4208/LICENSE
        test "$(modinfo -k "$kernel_version" -n bluetooth)" = \
            "/lib/modules/${kernel_version}/updates/bluetooth.ko"
        test "$(modinfo -k "$kernel_version" -F silverletter_bt_fix bluetooth)" = \
            broadcom-legacy-adv-mask-v1

        lsinitrd "$initramfs" > /tmp/silverletter-initramfs-list
        grep -q '/applespi\.ko' /tmp/silverletter-initramfs-list
        grep -q '/spi-pxa2xx-platform\.ko' /tmp/silverletter-initramfs-list
        grep -q '/brcmfmac\.ko' /tmp/silverletter-initramfs-list
        grep -q '/brcmfmac-wcc\.ko' /tmp/silverletter-initramfs-list
        grep -q '/updates/snd-hda-codec-cs420x\.ko' /tmp/silverletter-initramfs-list
        grep -q '/updates/bluetooth\.ko' /tmp/silverletter-initramfs-list
        if [[ "$(modinfo -k "$kernel_version" -F filename btrfs)" != '(builtin)' ]]; then
            grep -q '/btrfs\.ko' /tmp/silverletter-initramfs-list
        fi
        grep -q '/nvme\.ko' /tmp/silverletter-initramfs-list
        grep -q '/i915\.ko' /tmp/silverletter-initramfs-list
        grep -q '/firmware/i915/skl_dmc_ver1_27\.bin' /tmp/silverletter-initramfs-list
        if grep -Eq '/firmware/(nvidia|amdgpu|radeon|xe)/|/(amdgpu|radeon|nouveau|nvidia|xe|qla2xxx|qla4xxx|lpfc|mpt3sas|mpt2sas)\.ko' /tmp/silverletter-initramfs-list; then
            echo "Unexpected GPU or storage contents in MacBook9,1 initramfs" >&2
            exit 1
        fi
        rm -f /tmp/silverletter-initramfs-list
        ;;
    *)
        echo "Unknown hardware profile: $profile" >&2
        exit 1
        ;;
esac
