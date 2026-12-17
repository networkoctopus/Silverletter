<h1>
  <img src="build_files/post-deploy-setup/silverletter-setup.svg" width="48" align="absmiddle">
  Silverletter
</h1>

**A love letter to 'old' hardware, delivered as a bootc image**

Silverletter is a bootable container for selected Intel Mac computers, based on [Fedora Silverblue](https://fedoraproject.org/atomic-desktops/silverblue/). The Intel images on `main` currently track Fedora 44. This `testing` branch evaluates Fedora 45; the separate Asahi variant remains on Fedora 44.

## Fedora 45 testing

Both Intel Containerfiles select `silverblue-main:45` and matching
`akmods:main-45`. Build from `testing` with variant `macbook9` (or `x86` for
the MacBook Air), publish enabled and tag `testing`. Do not publish this
experiment as `latest` or merge it to `main` until build and physical checks pass.

The inspected Fedora 45 base and akmods images both use kernel
`7.3.6-300.fc45.x86_64`, within the audio integration's supported series.
Image availability and kernel-series support do not establish that our packages,
custom modules, themes or first-login setup work on Fedora 45. A full GitHub
image build, followed by reboot and hardware/desktop checks, is required.
Retain the known-working Fedora 44 deployment for rollback.

Fedora 45 uses GNOME 51. The updater indicator uses its pinned GNOME 51 implementation
and new ID; if you previously customized enabled extensions, enable **Uupd
Activity Indicator** in Extensions after upgrading. Existing user preferences
are not rewritten. The Air's Thunderbolt indicator declares GNOME 51 support
after source/API review, but still needs a desktop test on that hardware.

## Slim images and zstd:chunked on testing

The `slim-images` changes are merged into `testing`. In GitHub Actions select
branch **`testing`**, your image variant, **publish**, and tag **`testing`**.
One run builds the OS, rechunks it and publishes using **zstd:chunked** with
stock compression defaults. No intermediate gzip build or second workflow run
is needed. The `main` branch and its `latest` images retain their existing
build pipeline.

The build preserves the base RPM inventory, except the intentionally excluded
`htop`, `nvtop` and unused `hwloc-libs`. Newly added build dependencies are
explicitly removed without autoremove. Each build records its pinned base
reference and original package inventory in `/usr/share/silverletter/`.
Images are repacked with the stock `rpm-ostree compose build-chunked-oci`
command, format 2, targeting 255 data layers plus one OSTree metadata layer.
Publication uses OCI manifests and verifies registry compression and chunk
annotations before signing the published digest. Non-publishing runs validate
compressed OCI output on the GitHub runner as well.

Publication compresses once and copies the immutable manifest to the dated tag,
verifying identical manifests before signing. To compare Chunkah with the
native rechunker on the same built image, use tag **`testing-chunkah`** instead.
This publishes a separate comparison image and leaves normal testing intact.
See [the comparison instructions](docs/chunkah-comparison.md) for measurements,
deployment checks and returning to the normal tag.

Clients must support zstd:chunked before switching; bootc 1.17.1 was verified
on the tested Fedora deployment. See [roadmap.md](roadmap.md) for compatibility
checks and the earlier gzip/zstd comparison results. Both Intel variants are
reported working with native rechunking. Chunkah needs separate deployment
checks; Asahi deployment remains unverified.

Optional MacTahoe/WhiteSur themes, icons, cursors and Firefox styling are now
downloaded by **Silverletter Setup** when selected. Downloads use pinned
revisions and SHA-256 checksums. Themes and icons install under your XDG data
directory (`~/.local/share/themes` and `~/.local/share/icons` by default), with
archives cached under `~/.cache/silverletter/appearance`. No theme compilation
or administrator password is needed. Adwaita, stock GDM and the paired
wallpapers remain available offline.

When moving from an image with bundled optional themes, open Setup and apply
the desktop appearance once to install your own copy. GNOME falls back to
stock styling while those assets are absent. User-installed styles persist
across image updates and rollbacks. Reverting appearance in Setup restores
Adwaita and keeps downloaded styles available in Tweaks.

After the MacBook9,1 registry build succeeds, switch when ready:

```sh
sudo bootc switch ghcr.io/networkoctopus/silverletter-macbook9:testing
sudo systemctl reboot
```

Retain the previous deployment until hardware and Setup checks pass. Use
`sudo bootc rollback` and reboot to return to it. No hardware driver, firmware
or power-setting changes accompany the slimming and compression changes.

Instead of relegating my 11-year-old, 11-inch laptop to the gap in my couch - I wanted a reliable, modern and secure system with all necessary drivers included, kept close to its upstream base, and carefully tuned to **maximise battery life***.

This began as a playground for bootc using the excellent [Universal Blue image-template](https://github.com/ublue-os/image-template). It became my daily driver in early 2026 and eventually felt worth sharing.

## What's in this image - credits to the maintainers of these projects

- A mostly stock Fedora Silverblue experience using Universal Blue's [`silverblue-main`](https://github.com/ublue-os/main) base image
- Stock GNOME login screen (GDM)
- MacBook Air Broadcom Wi-Fi from [Universal Blue akmods](https://github.com/ublue-os/akmods); Intel Mac camera support from the [FaceTime HD driver](https://github.com/patjak/facetimehd) and [firmware extractor](https://github.com/patjak/facetimehd-firmware)
- The MacBook9,1 image uses Fedora's in-tree Broadcom Wi-Fi driver and a pinned [Weegee CS4208 audio driver](https://github.com/Weegee/macbook91-cs4208-pub), with initialization code inherited from [leifliddy's MacBook audio driver](https://github.com/leifliddy/macbook12-audio-driver).
- Thunderbolt power tuning*, PCIe ASPM tuning, firmware compatibility tweaks, [PowerTOP](https://github.com/fenrus75/powertop) tuning, Wi-Fi power saving enable by default
- A smaller, hardware-focused initramfs that reduced boot time from ~40 to ~25 seconds on my machine. The initramfs in [`silverblue-main`](https://github.com/ublue-os/main) is ~230MB+ whereas this image's initramfs is ~75MB. Since updates occur on restart, I figured the faster boot was worth pursuing.
- [mbpfan](https://github.com/linux-on-mac/mbpfan) for MacBook fan control
- [uupd](https://github.com/ublue-os/uupd) automatic system and Flatpak updates, with restart notifications using [uupd Indicator](https://github.com/Vyachean/uupd-indicator)
- GNOME extensions installed and enabled system-wide: [AppIndicator and KStatusNotifierItem Support](https://extensions.gnome.org/extension/615/appindicator-support/), [Xremap](https://extensions.gnome.org/extension/5060/xremap/), [Vitals](https://extensions.gnome.org/extension/1460/vitals/), [User Themes](https://extensions.gnome.org/extension/19/user-themes/), [Dash to Dock](https://extensions.gnome.org/extension/307/dash-to-dock/),
- Thunderbolt* can be enabled or disabled via tray icon

## Optional items

- macOS style keyboard remapping provided by [Toshy](https://github.com/RedBearAK/Toshy)
- macOS inspired desktop and Firefox theming from [WhiteSur GTK and Shell styling](https://github.com/vinceliuice/WhiteSur-gtk-theme)
- Setup app that adds/removes these items and can restore the default GNOME Flatpak apps from [Flathub](https://flathub.org/) aswell as replace existing ones with Flathub counterparts (The upstream image exchanges the Fedora flatpak repo for Flathub's) 

Setup output, including Toshy's interactive installer output, is saved to
`~/.local/state/silverletter/initial-setup.log` (or `$XDG_STATE_HOME/silverletter/initial-setup.log`
when set). The log is replaced on each setup run; hidden password input is not recorded.

Toshy's Python runtime and keymapper are built into each image from pinned
revision `bd8dbdfe80b374ca2bb0696d611f840df54984de` (v26.12.0). Setup enables
Toshy for the current user without downloading or compiling dependencies.
Personal settings remain in `~/.config/toshy`; existing installations are
backed up under `~/.local/state/silverletter/toshy-setup-*` before migration.
The first activation may need sudo to grant keyboard access and a new login.
After booting this image, select Toshy in the setup app's **Install selected**
page to migrate or repair an existing installation. `toshy-reinstall` uses the
same setup app backend. Removing Toshy disables its user components and keeps
personal settings; the shared runtime remains part of the image.

If rolling back to an older image that predates the packaged runtime, restore
the saved `legacy-venv` to `~/.config/toshy/.venv` and remove the runtime link at
`~/.local/state/toshy/runtime`, or reinstall Toshy using that older image's setup.
Keep the backup until the new deployment has been tested.

The runtime follows image updates and rollbacks. When changing the pinned Toshy
revision, refresh the user files through setup too. This uses upstream's
`install-user-files` mechanism; Silverletter patches per-user removal to leave
image-owned input rules intact. To update the pin, change
`build_files/toshy/version.env` (including the archive checksum), review the
integration patch and pinned Python dependencies in `build_files/toshy/constraints.txt`,
and verify the runtime build on each supported Fedora release. Each image also
records its installed Python packages in
`/usr/share/silverletter/toshy/installed-packages.txt`.

Newly installed build-only packages are removed after the image's build
steps finish. Packages already present in the original base are preserved
(with the three exclusions above), and native runtime libraries are explicit RPM dependencies. Cleanup
does not run autoremove; the build rechecks Toshy and the setup UI afterward.
The removed package names and installed sizes are recorded in
`/usr/share/silverletter/toshy/removed-build-packages.tsv`.

On GNOME 51, the uupd indicator is installed from the checksum-pinned, compiled
ZIP in upstream's [v2 test release](https://github.com/Vyachean/uupd-indicator/releases/tag/v2).
GNOME 50 retains its compatible source revision. Both variants are checked for
JavaScript entrypoints, relative imports, metadata compatibility, and compiled
settings schemas during the image build.

See [roadmap.md](roadmap.md) for validation results and remaining deployment checks.

## Screenshot

![Silverletter screenshot](assets/screenshot01.jpg)

## Hardware compatibility

### Tested

| Machine | Image |
| --- | --- |
| 11-inch MacBook Air, Early 2015 (`MacBookAir7,1`) | `ghcr.io/networkoctopus/silverletter:latest` |
| 12-inch Retina MacBook, Early 2016 (`MacBook9,1`) | `ghcr.io/networkoctopus/silverletter-macbook9:latest` |
| Apple silicon M2 Mac | `ghcr.io/networkoctopus/silverletter-asahi:testing` |

On MacBook9,1, internal speakers, internal microphone, wired headphone output,
headphone plug/unplug switching and deep suspend/resume have been verified on
physical hardware. The internal audio uses four channels (two stereo pairs)
and software volume control. Wired headset microphones are not detected; the
internal microphone remains in use. See the [audio integration notes](docs/cs4208-resume-test.md)
for source pins and kernel compatibility. HDMI audio and USB-C display output
are not covered by this audio validation.

### Candidates (not tested)

| Machine | Model identifier |
| --- | --- |
| 13-inch MacBook Air, Early 2015 or 2017 | `MacBookAir7,2` |
| 11-inch MacBook Air, Mid 2013 or Early 2014 | `MacBookAir6,1` |
| 13-inch MacBook Air, Mid 2013 or Early 2014 | `MacBookAir6,2` |
| 11-inch MacBook Air, Mid 2012 | `MacBookAir5,1` |
| 13-inch MacBook Air, Mid 2012 | `MacBookAir5,2` |

Other models may not boot because the images contain hardware-specific configuration.


## *Battery

One of my primary goals was to maximise battery life - this image includes a number of optimisations to help in this regard. 
My 11" machine draws around **4–4.5 W** which equates to ~10 hours of battery life (50% display brightness with Wi-Fi enabled and no apps running).  
With auto-brightness off and brightness at minimum, power usage diops to **3.3–3.5 W**  (Not that I use my machine this way, just for reference)

An unnecessary power draw on this hardware is [unused Thunderbolt controllers](https://wiki.archlinux.org/title/Mac/Troubleshooting#Disabling_Thunderbolt)

> [!IMPORTANT]
> **Thunderbolt is intentionally disabled by default to save power.** If you rely on that port on the daily, this image is probably not for you. I hardly use mine, so the multiple watts—and hours—of power savings are worth it.

This disablement applies only to the `silverletter` image.

Thunderbolt can be temporarily enabled via the included GNOME extension - however it's experimental and will be disabled again at suspend/reboot.

This re-enablement has been tested with an Apple Thunderbolt to Gigabit Ethernet Adapter; other Thunderbolt devices may work but are not guaranteed.

## Power saving audit

There is an included power-audit script which can check if all power saving features are enabled or not:

```bash
sudo power-audit.sh
```


## Switch from another bootc/rpm-ostree system

If you already run a bootc-managed system, inspect its current state first:

```bash
sudo bootc status
```

Select the image for your hardware. For MacBookAir7,1:

```bash
sudo bootc switch ghcr.io/networkoctopus/silverletter:latest
```

For MacBook9,1, including a switch from its `testing` tag:

```bash
sudo bootc switch ghcr.io/networkoctopus/silverletter-macbook9:latest
```

Do not use the Air image on MacBook9,1. After the appropriate switch, check the
staged deployment and reboot:

```bash
sudo bootc status
sudo systemctl reboot
```

After rebooting, verify the booted image:

```bash
sudo bootc status
```

If the new deployment does not suit your machine, boot the previous deployment from the boot menu or roll back:

```bash
sudo bootc rollback
sudo systemctl reboot
```

## Install with the Anaconda ISO

The installer ISO is built weekly. Open the [Build disk images workflow](https://github.com/networkoctopus/Silverletter/actions/workflows/build-iso.yml), select the newest successful scheduled run, and download the artifact from the **Artifacts** section at the bottom of the run page. Extract the archive to get the Anaconda ISO, then write it to a USB drive with your preferred image writer.

Note: GitHub requires you to be signed in to download workflow artifacts.

> [!CAUTION]
> Installing will erase the selected disk/partition. Back up anything important and carefully confirm the target drive in Anaconda.

## Updating

The two Intel `latest` images are built in the same workflow after code pushes
to `main` and **twice weekly**, every Wednesday and Sunday. Each image publishes
independently; confirm the job for your hardware succeeds before switching.

`uupd` checks for and stages system and Flatpak updates automatically. The panel indicator shows update activity and tells you when a reboot is needed to enter the staged deployment. GNOME Software updates are disabled because `uupd` handles them.


## Disclaimer

Have fun, but there are no warranties. This personal project is shared in the hope that it is useful. It has only been validated on the test machine, and may fail to boot or work correctly elsewhere. Keep backups and know how to select an earlier deployment before experimenting.

Silverletter is not provided or supported by Apple, Intel, Red Hat, the Fedora Project, Universal Blue, or the Asahi Linux project. Official Fedora software is available from the [Fedora Project](https://fedoraproject.org/).

Apple, Mac, MacBook Air, MacBook Pro, macOS, and Apple silicon are trademarks of Apple Inc. Intel and Thunderbolt are trademarks of Intel Corporation or its subsidiaries. Fedora is a trademark of Red Hat, Inc. Linux® is the registered trademark of Linus Torvalds in the U.S. and other countries.


## Experimental Apple silicon build using Fedora Asahi Remix

I liked using the above for my 'old' hardware I decided to try it out on my 'new' M2 machine. It's being tested using the experimental and unofficial base image from [Fedora Asahi Remix Atomic Silverblue image](https://github.com/fedora-asahi-remix-atomic-desktops/images). The build shares the desktop customisations without applying the power optimisation of the Intel variant.

The image is published separately as:

```text
ghcr.io/networkoctopus/silverletter-asahi:testing
```
