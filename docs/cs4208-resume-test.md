# CS4208 Weegee driver integration

Status: default MacBook9,1 audio driver. Internal speakers, internal microphone,
wired headphone output, jack switching and deep suspend/resume have been
verified on physical hardware with the original 7.2 integration. It replaces
the leifliddy driver and its stereo soft-volume policy. The previous
`cs4208-resume-order-v1` candidate did not restore speakers after deep sleep;
this candidate replaces it rather than stacking more patches on it.

## Source and scope

- Driver: <https://github.com/Weegee/macbook91-cs4208-pub>
- Pinned commit: `3a404c2a89edc7a16c431419b6f0bdd508db358f`
- Upstream version: `20261119.01`
- Silverletter marker: `weegee-20261119.01-v1`

The driver gates its new path on MacBook9,1 DMI and matching CS4208 codec
identity. It explicitly programs the speaker converter's separate channel-count
register, uses the physical speaker converter, and fixes playback at four
channels, 44.1 kHz, S16_LE. The paired WirePlumber/ACP files provide software
volume, stereo-to-four-channel duplication, and a route that remains available
when headphones are inserted. The driver handles jack routing itself. The old
stereo soft-volume policy is not installed alongside these files.

Silverletter applies one ACP profile correction: `paths-output` must reference
the speaker path **without** its `.conf` suffix, because PipeWire appends it.
The upstream suffixed reference made PipeWire attempt `.conf.conf`; on our host
the resulting empty route displayed `macbook91-output-speaker`, type Unknown,
priority 0. The corrected reference loads the upstream path's stock translated
`Speakers` description, speaker type and priority 100. The path contents and
kernel driver are unchanged. Because the previously skipped path also contains
hardware mixer settings, this is not merely a cosmetic node-name override.
The corrected label and speaker/internal-microphone playback/capture and jack
switching before and after suspend have been verified on physical hardware.

Default output selection is left to WirePlumber, which stores user selections
and history. This driver's internal node is named `analog-surround-40` rather
than the old driver's `analog-stereo`; an old saved selection may therefore be
unavailable and another remembered output may win on first boot. Selecting the
internal output in Sound Settings saves the new preference. Do not force an
internal default at every login, clear all user state, disable network outputs,
or embed any soundbar/network identifiers in the image to work around that.

The upstream maintainer reports repeated successful deep sleeps on this model.
Our own hardware results are separate from those reports. Our earlier
unsuccessful Boot Camp replay also wrote the converter channel-count register,
so that register alone is not a confirmed explanation here. The original
release's upstream hardware results were carried forward from code-identical
earlier releases, not a fresh hardware run.
Wired headset microphones are not detected: the internal microphone is used.
HDMI behavior is not covered by our hardware checks.

We build directly, without DKMS, against the exact image kernel-devel package.
`prepare-weegee.sh` supplies upstream's assembler an offline cache extracted
from the kernel.org archive matching that kernel release. The archive is checked
against kernel.org's published SHA-256 checksum (HTTPS, not independent OpenPGP
signature verification), on every use. This cache is shared with our existing
Bluetooth builder. Thus the private HDA headers and baseline codec source match
the kernel.org release, rather than the driver's older bundled snapshot; Fedora
patches are not separately reconstructed. Upstream's existing lock entries
remain enforced, and its patches apply with zero fuzz. New tag hashes are
recorded in the disposable build checkout, anchored by the archive checksum.
Only the reviewed 6.18, 7.2 and 7.3 series are accepted; another series fails closed
until reviewed. Exact-kernel assembly is a Silverletter adaptation, so upstream
hardware results cannot establish its behavior either.

No live reload, suspend hook, automatic suspend, global power-saving change, or
kernel-argument change is installed. The unproven `a1534_amp` programming path
remains off by default; do not enable it. The separate instant wake from
open-lid deep sleep is not claimed fixed. MacBookAir and Asahi builds are unchanged.

## Original integration validation (2026-10-25)

The following build results refer to version 20261021.01, previously pinned at
`0c7cc3c7c05d97911fd400af1d48a6ebb4b55570`.

- Exact-release source assembly and private-header byte comparisons passed for
  Linux 7.2.11; source manifests and vendored-sequence checksums passed.
- The candidate compiled and installed in a disposable Fedora container against
  `7.2.11-200.fc44.x86_64`, with matching vermagic, expected module/source markers
  and module version `20261021.01+65ffca6f1eac5c16`. Companion policy copies
  matched upstream and the old policy was absent. Optional BTF generation was
  skipped because vmlinux was unavailable; pahole was also unavailable.
- New shell scripts passed ShellCheck. Hardware gating, shell syntax and workflow
  YAML parsing passed. The earlier experimental publication guard was removed
  when this driver became the default on `testing`.
- The upstream suite, using its released source assembly in a separate
  unprivileged container environment, reported **237 passed, 0 failed, 14
  blocked**. The blocked checks require kernel build headers in that test
  container, Arch packaging facilities/artifacts, or physical hardware. This
  is not a complete upstream release qualification.
- The published bootc image was subsequently booted on physical hardware.
  Speakers, volume control, internal microphone and headphone plug/unplug work
  before and after deep suspend/resume. Volume-key feedback was intermittently
  silent but could not be reproduced consistently; no workaround is installed.

## Kernel 7.3 refresh (2026-12-05)

The Fedora 44 base now uses 7.3.6. Upstream 20261119.01 includes a MacBook9,1
fixup override needed because Linux 7.3 otherwise selects a MacBook Air quirk
that disables speaker pin 0x1d. It also cleans both playback converters before
restoring routing after a jack event. We retain the ACP path-reference fix.
The initialization sequence is unchanged, and amplifier programming stays off.
Upstream's updated `hw.runtime_20261119_01` record reports audio verification
on CachyOS 7.3, but explicitly excludes suspend from that test; some accompanying
release notes still describe the earlier compile-only state. That report is
not a suspend/resume result for our Fedora image.

Local verification of this refresh:

- Offline source assembly, manifests, exact private-header comparisons, model
  guards and ACP patch checks passed for 7.3.6 and 7.2.11.
- Compilation and installation in a disposable container passed against Fedora
  `7.3.6-200.fc44.x86_64`, with matching stock vermagic, expected source markers
  and module version `20261119.01+09449165b5d1abfd`. The ACP reference and removal
  of the old policy were checked. The compiler reported a GCC package-revision
  difference (same 16.2.1 compiler family); optional BTF was skipped without
  vmlinux/pahole. No candidate module was loaded during that compile check.
- ShellCheck, shell syntax, hardware gating and workflow YAML checks passed.
- The upstream suite with its released source assembly reported 324 passed,
  0 failed and 15 blocked in an unprivileged container. Hardware, missing build
  environment and packaging/artifact gates remain outside that run's coverage.

The refreshed GitHub bootc build subsequently succeeded and was booted on the
physical MacBook9,1. The user confirmed audio works before and after
suspend/resume and approved promotion to `main`. The detailed microphone and
headphone hotplug checks above refer to the original integration; they were
not separately reported again for the kernel 7.3 refresh.

## Publication

The validated integration is promoted to `main`. The `testing` branch is kept
and synchronized with this promotion. Main-branch code pushes build both Intel
variants in the same workflow: `silverletter:latest` for MacBookAir7,1 and
`silverletter-macbook9:latest` for MacBook9,1. Jobs publish independently; check
the MacBook9,1 job succeeds before switching from its `testing` tag to `latest`.

## Build and identify

In GitHub's manual build workflow select:

- branch: `testing`
- variant: `macbook9`
- tag: `testing` (or another normal manual-build tag)
- publish: enabled when ready to deploy

No extra audio flag, build argument or special tag is needed: every MacBook9,1
build from this branch uses the driver and companion profiles. Local builds use
`Containerfile.macbook9` normally. Image validation checks module selection,
identity, companion files and initramfs inclusion, but cannot establish audible
output or resume reliability. Existing workflow triggers/publication rules are
unchanged; pushing `testing` alone does not automatically publish an image.

After booting the candidate (not by live-loading it):

```sh
modinfo -F silverletter_audio_fix snd_hda_codec_cs420x
# weegee-20261119.01-v1
modinfo -F silverletter_audio_source snd_hda_codec_cs420x
# 3a404c2a89edc7a16c431419b6f0bdd508db358f
cat /sys/module/snd_hda_codec_cs420x/version
cat /sys/module/snd_hda_codec_cs420x/parameters/a1534_amp
# N
```

`modinfo` identifies the file on disk. The sysfs version identifies the loaded
module and should match `modinfo -F version snd_hda_codec_cs420x`.

## Physical validation

Keep a known-working bootc deployment for rollback and boot the candidate
normally. **Never unload, unbind or rebind the audio driver:** our earlier live
reload caused a kernel Oops. If an Oops occurs, stop and reboot/roll back.

Start at a low desktop volume (e.g. 10%); confirm the slider actually attenuates
speakers before increasing it. Check speaker/headphone playback, plug/unplug
both ways, internal microphone, and recording during jack changes. A stored
stereo profile may no longer exist: if necessary select the new internal
speakers/headphones four-channel profile in Sound Settings. Do not clear all
WirePlumber state or change unrelated network audio devices automatically.

Once baseline audio works, select deep sleep for this boot only:

```sh
echo deep | sudo tee /sys/power/mem_sleep
cat /sys/power/mem_sleep
```

Leave runtime audio power-saving and other settings unchanged. Test lid-close
sleep first; menu/open-lid sleep previously woke immediately. Confirm lid-open
wake and audible output, not merely a successful resume log. Inspect:

```sh
journalctl -k -b --no-pager | grep -E 'A1534|CS4208|PM: suspend|Oops:|BUG:|timeout'
```

Exercise at least five cycles, both idle and playing across suspend, headphones
connected/disconnected, and jack changes after wake. Include a longer sleep,
microphone recording after wake, ordinary playback after runtime idle, and clean
reboot/shutdown. Record failures honestly; successful compilation is not a fix.

## Offline regression checks

```sh
bash tests/test-hardware-gating.sh
bash tests/test-cs4208-driver.sh /path/to/pinned/checkout \
  /path/to/linux-7.3.6.tar.xz /path/to/sha256sums.asc \
  7.3.6-200.fc44.x86_64
```

These checks use disposable source copies and never access audio hardware.
Compile testing belongs in a disposable build container, not a live install.
