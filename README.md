<h1>
  <img src="build_files/branding/silverletter.svg" width="48" align="absmiddle">
  Silverletter
</h1>

**A love letter to 'old' hardware, delivered as a bootc image**

Silverletter is a bootable container for selected Intel Mac computers, based on [Fedora Silverblue](https://fedoraproject.org/atomic-desktops/silverblue/). The images currently track [Fedora 45](https://fedoraproject.org).

Instead of relegating my 11-year-old, 11-inch laptop to the gap in my couch - I wanted a reliable, modern and secure system with all necessary drivers included, kept close to its upstream base, and carefully tuned to **maximise battery life***.

This began as a playground for bootc using the excellent [Universal Blue image-template](https://github.com/ublue-os/image-template). It became my daily driver in early 2026 and eventually felt worth sharing.

## What's in this image - credits to the maintainers of these projects

- A mostly stock Fedora Silverblue experience using Universal Blue's [`silverblue-main`](https://github.com/ublue-os/main) base image
- MacBook Air Broadcom Wi-Fi from [Universal Blue akmods](https://github.com/ublue-os/akmods); Intel Mac camera support from the [FaceTime HD driver](https://github.com/patjak/facetimehd) and [firmware extractor](https://github.com/patjak/facetimehd-firmware)
- The MacBook9,1 image uses Fedora's in-tree Broadcom Wi-Fi driver and a pinned [Weegee CS4208 audio driver](https://github.com/Weegee/macbook91-cs4208-pub), with initialization code inherited from [leifliddy's MacBook audio driver](https://github.com/leifliddy/macbook12-audio-driver).
- Thunderbolt power tuning*, PCIe ASPM tuning, firmware compatibility tweaks, [PowerTOP](https://github.com/fenrus75/powertop) tuning, Wi-Fi power saving enable by default
- A smaller, hardware-focused initramfs that reduced boot time from ~40 to ~25 seconds on my machine. The initramfs in [`silverblue-main`](https://github.com/ublue-os/main) is ~230MB+ whereas this image's initramfs is ~75MB. Since updates occur on restart, I figured the faster boot was worth pursuing.
- [mbpfan](https://github.com/linux-on-mac/mbpfan) for MacBook fan control
- [uupd](https://github.com/ublue-os/uupd) automatic system and Flatpak updates, with restart notifications using [uupd Indicator](https://github.com/Vyachean/uupd-indicator)
- GNOME extensions installed and enabled system-wide: [AppIndicator and KStatusNotifierItem Support](https://extensions.gnome.org/extension/615/appindicator-support/), [Xremap](https://extensions.gnome.org/extension/5060/xremap/), [Vitals](https://extensions.gnome.org/extension/1460/vitals/), [User Themes](https://extensions.gnome.org/extension/19/user-themes/), [Dash to Dock](https://extensions.gnome.org/extension/307/dash-to-dock/),
- Thunderbolt* can be enabled or disabled via tray icon

## Optional items

- On both Intel MacBooks, F3 opens the GNOME overview and F4 opens the app grid without Fn, even without Toshy.
- macOS style keyboard remapping provided by [Toshy](https://github.com/RedBearAK/Toshy)
- Optional macOS inspired desktop and Firefox styling, downloaded through Silverletter Setup. The login screen uses stock GDM with the Silverletter logo.
- Setup app that enables these options and can restore the default GNOME Flatpak apps from [Flathub](https://flathub.org/) or replace existing apps with their Flathub counterparts.

## Screenshot

![Silverletter screenshot](assets/screenshot01.jpg)

## Hardware compatibility

### Tested

| Machine | Image |
| --- | --- |
| 11-inch MacBook Air, Early 2015 (`MacBookAir7,1`) | `ghcr.io/networkoctopus/silverletter-macbookair7.1:latest` |
| 12-inch Retina MacBook, Early 2016 (`MacBook9,1`) | `ghcr.io/networkoctopus/silverletter-macbook9.1:latest` |
| Apple silicon M2 Mac | `ghcr.io/networkoctopus/silverletter-asahi:latest` |

On `MacBook9,1`, starting deep suspend with the lid open temporarily disables lid wake to prevent an immediate resume. Press the **power button** to wake the Mac. Closing and reopening the lid during that sleep may not wake it. If you suspend by closing the lid, opening it can still wake the Mac.

### Candidates (not tested)

The MacBook Air image (`ghcr.io/networkoctopus/silverletter-macbookair7.1:latest`) is the closest match for these models, but as I don't have access to them, [their power tuning remain less optimised.](#candidate-power-tuning)

| Machine | Model identifier |
| --- | --- |
| 13-inch MacBook Air, Early 2015 or 2017 | `MacBookAir7,2` |
| 11-inch MacBook Air, Mid 2013 or Early 2014 | `MacBookAir6,1` |
| 13-inch MacBook Air, Mid 2013 or Early 2014 | `MacBookAir6,2` |
| 11-inch MacBook Air, Mid 2012 | `MacBookAir5,1` |
| 13-inch MacBook Air, Mid 2012 | `MacBookAir5,2` |
| 13-inch Retina MacBook Pro, Late 2013 or Mid 2014 | `MacBookPro11,1` |
| 15-inch Retina MacBook Pro, Late 2013 or Mid 2014 (Intel graphics only) | `MacBookPro11,2` |
| 13-inch Retina MacBook Pro, Late 2012 or Early 2013 | `MacBookPro10,2` |
| 13-inch MacBook Pro, Mid 2012 | `MacBookPro9,2` |

The 12-inch MacBook image (`ghcr.io/networkoctopus/silverletter-macbook9.1:latest`) is the closest match for the two models below. Audio, keyboard, trackpad and suspend/resume may require additional model-specific fixes.

| Machine | Model identifier |
| --- | --- |
| 12-inch Retina MacBook, 2017 | `MacBook10,1` |
| 12-inch Retina MacBook, Early 2015 | `MacBook8,1` |

Other models may not boot because the images contain hardware-specific configuration.

## *Battery

One of my primary goals was to maximise battery life - this image includes a number of optimisations to help in this regard. 
My 11" machine draws around **4–4.5 W** which equates to ~10 hours of battery life (50% display brightness with Wi-Fi enabled and no apps running).  
With auto-brightness off and brightness at minimum, power usage diops to **3.3–3.5 W**  (Not that I use my machine this way, just for reference)

An unnecessary power draw on this hardware is [unused Thunderbolt controllers](https://wiki.archlinux.org/title/Mac/Troubleshooting#Disabling_Thunderbolt)

> [!IMPORTANT]
> **Thunderbolt is intentionally disabled by default to save power.** If you rely on that port on the daily, this image is probably not for you. I hardly use mine, so the multiple watts—and hours—of power savings are worth it.

**Thunderbolt can be temporarily enabled** via the included GNOME extension - however it's experimental and will be disabled again at suspend/reboot.

This re-enablement has been tested with an Apple Thunderbolt to Gigabit Ethernet Adapter; other Thunderbolt devices may work but are not guaranteed.

<a name="candidate-power-tuning"></a>

> [!NOTE]
> On the untested MacBook Air and MacBook Pro models, the Air image still blacklists the Thunderbolt driver, but the tray toggle only works on `MacBookAir7,1`. The image also limits `mbpfan`, PCIe ASPM overrides and sleep workarounds to the `MacBookAir7,1`.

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

Select the image that matches your hardware. Use `:testing` in place of `:latest` for the testing channel.

For the MacBook Air (`MacBookAir7,1`):

```bash
sudo bootc switch ghcr.io/networkoctopus/silverletter-macbookair7.1:latest
```

For the 12-inch MacBook (`MacBook9,1`):

```bash
sudo bootc switch ghcr.io/networkoctopus/silverletter-macbook9.1:latest
```

These images contain different hardware configuration. After switching to the
matching image, check the staged deployment and reboot:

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

## Install from ISO

ISOs are built on the first day of each month at 03:00 UTC.
Open the workflow for your model, select the newest successful run, and
download the matching artifact from its
**Artifacts** section.

| Machine | Installer downloads | Artifact |
| --- | --- | --- |
| 11-inch MacBook Air (`MacBookAir7,1`) | [MacBook Air ISO](https://github.com/networkoctopus/Silverletter/actions/workflows/build-iso.yml?query=branch%3Amain) | `silverletter-macbookair7.1-anaconda-iso` |
| 12-inch Retina MacBook (`MacBook9,1`) | [MacBook ISO](https://github.com/networkoctopus/Silverletter/actions/workflows/build-iso.yml?query=branch%3Amain) | `silverletter-macbook9.1-anaconda-iso` |

Extract the matching archive to get the ISO, then write it to a USB drive with your preferred image writer.
Boot the USB and choose **Install Silverletter** from the application overview.
Apple silicon uses an existing Asahi installation and a bootc switch instead.

Note: GitHub requires you to be signed in to download workflow artifacts.

> [!CAUTION]
> Installing will erase the selected disk/partition. Back up anything important and carefully confirm the target drive in Anaconda.

## Updating

All three variants are built **twice weekly**, every Wednesday and Sunday at
03:00 UTC.

`uupd` checks for and stages system and Flatpak updates automatically. The panel indicator shows update activity and tells you when a reboot is needed to enter the staged deployment. GNOME Software updates are disabled because `uupd` handles them.


## Disclaimer

Have fun, but there are no warranties. This personal project is shared in the hope that it is useful. It has only been validated on my test machines, and may fail to boot or work correctly elsewhere. Keep backups and know how to select an earlier deployment before experimenting.

Silverletter is not provided or supported by Apple, Intel, Red Hat, the Fedora Project, Universal Blue, or the Asahi Linux project. Official Fedora software is available from the [Fedora Project](https://fedoraproject.org/).

Apple, Mac, MacBook Air, MacBook Pro, macOS, and Apple silicon are trademarks of Apple Inc. Intel and Thunderbolt are trademarks of Intel Corporation or its subsidiaries. Fedora is a trademark of Red Hat, Inc. Linux® is the registered trademark of Linus Torvalds in the U.S. and other countries.


## Experimental Apple silicon build using Fedora Asahi Remix

The separate Asahi variant tracks Fedora 45.

I liked using the above for my 'old' hardware I decided to try it out on my 'new' M2 machine. It's being tested using the experimental and unofficial base image from [Fedora Asahi Remix Atomic Silverblue image](https://github.com/fedora-asahi-remix-atomic-desktops/images). The build shares the desktop customisations without applying the power optimisation of the Intel variant.

The image is published separately as:

```text
ghcr.io/networkoctopus/silverletter-asahi:latest
```
