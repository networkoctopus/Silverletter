"""Generate live-only configuration without changing the embedded payload."""
import json
import os
from pathlib import Path
import tomllib


def select_live_kernel(root, kernel):
    """Leave one boot-file pair for Titanoboa's modules/* wildcard copies."""
    modules = root / "usr/lib/modules"
    if not kernel or Path(kernel).name != kernel or not (modules / kernel / "vmlinuz").is_file():
        raise ValueError(f"Missing installed kernel boot image: {kernel}")
    for directory in modules.iterdir():
        if directory.is_dir() and directory.name != kernel:
            for name in ("vmlinuz", "initramfs.img"):
                (directory / name).unlink(missing_ok=True)


def configure(root, profile, reference, image_id):
    if profile not in ("macbookair7", "macbook9"):
        raise ValueError(f"Unsupported installer profile: {profile}")
    if not reference.startswith("ghcr.io/") or any(c.isspace() for c in reference):
        raise ValueError("Invalid installer payload reference")
    label = f"Silverletter-{profile}"
    kargs = []
    for path in sorted((root / "usr/lib/bootc/kargs.d").glob("*.toml")):
        kargs.extend(tomllib.loads(path.read_text()).get("kargs", []))
    # These are bootloader arguments, not shell commands.
    if any(any(c in arg for c in "\n\r'\"") for arg in kargs):
        raise ValueError("Unsupported characters in kernel arguments")
    live_args = (
        f"root=live:CDLABEL={label} rd.live.image "
        "inst.profile=silverletter rd.plymouth=0 plymouth.enable=0 systemd.show_status=yes"
    )
    if kargs:
        live_args += " " + " ".join(kargs)
    config = {
        "label": label,
        "grub2": {
            "timeout": 5,
            "entries": [
                {
                    "name": "Start Silverletter installer",
                    "linux": f"/images/pxeboot/vmlinuz {live_args}",
                    "initrd": "/images/pxeboot/initrd.img",
                },
                {
                    "name": "Start Silverletter installer (basic graphics)",
                    "linux": f"/images/pxeboot/vmlinuz {live_args} nomodeset",
                    "initrd": "/images/pxeboot/initrd.img",
                },
            ],
        },
    }
    directory = root / "usr/lib/bootc-image-builder"
    directory.mkdir(parents=True, exist_ok=True)
    # JSON is a YAML subset and is accepted by Titanoboa's yq reader.
    (directory / "iso.yaml").write_text(json.dumps(config, indent=2) + "\n")
    directory = root / "usr/share/anaconda"
    directory.mkdir(parents=True, exist_ok=True)
    (directory / "interactive-defaults.ks").write_text(
        f"bootc --source-imgref=containers-storage:{reference} "
        f"--target-imgref={reference}\n"
        "%post --erroronfail\n"
        "for user in $(awk -F: '$3 == 1000 {print $1}' /etc/passwd); do\n"
        '    usermod --home "/var/home/$user" "$user"\n'
        "done\n%end\n"
    )
    # Provide an installer launcher without starting it automatically.
    applications = root / "usr/share/applications"
    applications.mkdir(parents=True, exist_ok=True)
    (applications / "silverletter-install.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=Install Silverletter\n"
        "Exec=liveinst\nIcon=system-software-install\nTerminal=false\n"
        "Categories=System;\n"
    )
    directory = root / "usr/share/silverletter/installer"
    directory.mkdir(parents=True, exist_ok=True)
    (directory / "payload.json").write_text(json.dumps(
        {"reference": reference, "id": image_id, "profile": profile}, indent=2
    ) + "\n")


if __name__ == "__main__":
    select_live_kernel(Path("/"), os.environ["INSTALLER_KERNEL"])
    configure(Path("/"), os.environ["SILVERLETTER_HARDWARE_PROFILE"],
              os.environ["INSTALL_IMAGE_PAYLOAD"], os.environ["PAYLOAD_IMAGE_ID"])
