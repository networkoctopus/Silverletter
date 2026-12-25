# Intel installer builds

The ISO workflow uses a pinned Titanoboa action. It runs on the first of each
month at 03:00 UTC, or manually for x86, macbook9 or both. Code pushes do
not build ISOs. Asahi uses an existing installation and a bootc switch.

## Image separation

1. Pull the model's production latest image and record its digest and image ID.
2. Save it as an OCI archive for an offline handoff between the runner's Podman
   and the newer Podman inside the installer environment.
3. Build installer/Containerfile from that exact production digest.
4. In the temporary live environment, add Anaconda, live-session packages,
   removable-media EFI files and live boot configuration.
5. Regenerate that environment's initramfs with squashfs/overlay boot support,
   retaining its original kernel, custom modules and Mac driver configuration.
6. Import the original production image into the installer's private container
   storage. Check its image ID against the original. Anaconda installs this
   embedded image and tracks the original production registry reference.
7. Titanoboa packages the temporary environment as a live USB ISO.

Installer changes do not become part of the production payload. Anaconda still
writes the selected disk layout, local users and machine configuration during
installation. Disk selection remains interactive.

## Model handling

The Air live boot entries include acpi_osi=!Darwin and pci=hpbussize=8
from its production kargs.d configuration. The MacBook9,1 entries omit those
Air arguments. Each ISO has its own label, image payload, artifact and checksum.

The installed-image initramfs is not sufficient for a squashfs live root.
The installer build adds dracut-live and the dmsquash-live and
dmsquash-live-autooverlay modules. Btrfs and QEMU dracut omissions are lifted
only in the temporary environment. Other hardware exclusions remain in place.
The base can retain older kernel boot files. Remove their vmlinuz and
initramfs.img files from the temporary live environment before generating its
initramfs. Keep the kernel-core RPM's boot image and all module directories.
Titanoboa requires exactly one kernel/initramfs pair for its wildcard copies.
The embedded production image retains its original files.

The live desktop uses livesys-scripts and GNOME. Launch **Install Silverletter**
from the application overview. Updater timers and Silverletter Setup's automatic
first-login service are masked only in the temporary environment.

Both installer boot entries show kernel and systemd status messages with
Plymouth disabled. These options live in the ISO's GRUB menu only. On older
USB media, press `e` at that menu, remove `quiet rhgb` from the `linux` line,
append `rd.plymouth=0 plymouth.enable=0 systemd.show_status=yes` and press
Ctrl+X. Record the first failed unit and the last messages before boot stops.
If SELinux denials appear, repeat with `enforcing=0` added for that boot only
to see if permissive mode lets the live desktop start.

## Verification

The CI check verifies live modules, EFI files, Anaconda payload selection,
model-specific arguments, and the unchanged embedded production image ID.
The temporary validation container runs privileged for nested rootful Podman
and mounts a fresh temporary /run directory. CAP_SYS_ADMIN alone cleared the
user-namespace pause-process failure, but the next CI run failed preparing
overlay mounts with permission denied. Privileged mode lifts the outer
container's mount security restrictions as well. This applies only to the
runner's validation process; it changes neither image nor installed settings.
Configuration tests also run locally without building images.

A disposable Fedora 45 container test with Podman 6.2.1 imported a small
payload, then inspected it from fresh containers using both CAP_SYS_ADMIN
and privileged mode. Both returned the original image ID on the Fedora host.
This verifies the proposed configuration locally but does not reproduce the
Ubuntu runner's mount denial. The subsequent GitHub run passed privileged
validation for both Intel models, then exposed stale kernel boot files during
ISO assembly. With the single-kernel correction, both ISOs assembled
successfully. Output staging and publication still need a complete GitHub run.

A successful CI build is not physical installation validation. Test USB boot,
keyboard/trackpad, display and internal storage on both Intel models. In a VM,
test the installer through disk selection and first boot and confirm it tracks
the matching production latest reference. Then check normal update/rollback
behaviour. These checks are outstanding for the new installer flow.

Failures retain logs and image metadata under the model's diagnostics artifact.
Successful builds upload the ISO and SHA-256 checksum under the existing
per-model artifact names. Optional S3 uploads use separate model directories.
The workflow stages the ISO from Titanoboa's reported iso-dest output into
the workspace output directory before computing and verifying its checksum.
This handles the pinned action resolving the requested destination relative
to its own directory instead of the workspace.

## Upstream references

- [Titanoboa contract](https://github.com/ublue-os/titanoboa)
- [Bazzite installer preparation](https://github.com/ublue-os/bazzite/blob/main/installer/build.sh)
- [Bazzite Anaconda integration](https://github.com/ublue-os/bazzite/blob/main/installer/titanoboa_hook_postrootfs.sh)

The implementation keeps the model's production kernel and modules. Bazzite's
kernel-replacement step is specific to its setup and is not copied here.
