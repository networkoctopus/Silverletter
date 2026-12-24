"""Install Silverletter's shared desktop and boot artwork before dracut runs."""

from pathlib import Path
import shutil

import gi

gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf


def install(root):
    share = root / "usr/share"
    icon = share / "icons/hicolor/scalable/apps/silverletter.svg"
    icon.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(Path(__file__).with_name("silverletter.svg"), icon)

    # Keep upstream ID, ID_LIKE, VERSION_ID and bootc version metadata intact.
    release = root / "usr/lib/os-release"
    lines = release.read_text().splitlines()
    version = next(line.split("=", 1)[1].strip('"') for line in lines
                   if line.startswith("VERSION_ID="))
    # OpenLinuxBoot looks for "Fedora" in the OSTree title derived from PRETTY_NAME.
    fields = {
        "NAME": '"Silverletter"',
        "PRETTY_NAME": f'"Silverletter {version} (Fedora Remix)"',
        "LOGO": "silverletter",
    }
    lines = [line for line in lines if line.partition("=")[0] not in fields]
    lines.extend(f"{key}={value}" for key, value in fields.items())
    release.write_text("\n".join(lines) + "\n")

    # Fedora builds of GNOME Settings use fixed light and dark logo paths.
    pixmaps = share / "pixmaps"
    pixmaps.mkdir(exist_ok=True)
    spinner = share / "plymouth/themes/spinner"
    for path, size in (
        (pixmaps / "fedora_logo_med.png", 128),
        (pixmaps / "fedora_whitelogo_med.png", 128),
        (pixmaps / "silverletter.png", 96),
        (spinner / "watermark.png", 80),
    ):
        # A base logo can be a symlink to artwork shared by other applications.
        path.unlink(missing_ok=True)
        image = GdkPixbuf.Pixbuf.new_from_file_at_scale(str(icon), size, size, True)
        image.savev(str(path), "png", [], [])


if __name__ == "__main__":
    install(Path("/"))
