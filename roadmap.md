# Roadmap

Follow-ups from Fedora 45 testing. Both Intel Macs are reported working on the
current testing builds. Slimming, optional appearance downloads, native layer
chunking and zstd:chunked publication are accepted for Intel testing. Detailed
historical results and remaining follow-ups are recorded below.

## Completed for Intel testing: slimmer additions and standard image chunking

Status: **promoted to `main` with Fedora 45 for Intel, Chunkah and zstd:chunked
publication for both `latest` and `testing`. The Asahi base now selects Fedora 45;
its build and hardware validation remain outstanding.
Both Intel Macs have run the slimming changes; MacBook9,1 has booted the
Chunkah `testing` image.**

### Testing branch adoption

- Build from **`testing`**, select the variant, enable publishing and use tag
  **`testing`**. One run builds, rechunks, validates, publishes and signs; it no
  longer reads an intermediate `slim-testing` image or requires a second run.
- All variants on `testing` target 256 OCI layers with Chunkah and use Podman’s default
  zstd:chunked compression settings. Hardware support and base-package guards
  remain in place. Non-publishing runs also validate compressed OCI output.
- MacBook9,1 successfully booted the zstd image and verified the update marker.
  The recorded update needed 247.8 MB of layers and took 1m 53.9s, versus
  295.8 MB and 3m 19.6s on the regular `silverletter:latest` host. Deployment
  staging took 24s versus 23s. These are whole-path observations on different
  hardware and Fedora versions, not an isolated codec benchmark or proof of
  file-level partial downloads.
- [x] Build and deploy the integrated testing images for both Intel Macs. The
  user reports both are working; retain this as general deployment acceptance,
  rather than claiming every individual peripheral/preferences test was repeated.
- Retain only `main` and `testing` branches now that the slim work is merged.
  Existing experimental registry tags are unchanged.
  Asahi deployment and an explicit rollback exercise remain separate checks;
  neither is established by the Intel success reports. Main promotion is deferred.
- The implementation and experiment entries below describe the earlier
  `slim-images` work starting at `f5b0bdb`. Their two-run gzip/zstd instructions
  are historical; use the single-run testing workflow above going forward.

### Scope and defaults

- Preserve the Fedora/Silverblue base and the selected base release for each
  variant, including the current Fedora 44 Asahi base. No removal of base
  firmware, fonts, languages, desktop applications, printing, or accessibility
  components. The historical pruning inventory below is not an approved list
  for this project.
- Slim only Silverletter additions and their build dependencies. Keep Git,
  Toshy, uupd, the setup app, and all existing hardware support operational.
- Use ordinary RPM operations, upstream theme installers/prebuilt assets, XDG
  user directories, and maintained container/OSTree tools. No custom layer
  grouping, hand-pruned firmware lists, or replacement update mechanism.
- Keep stock GDM and an immediately usable Adwaita desktop. Installing optional
  themes must not be required for login, keyboard operation, or offline use.

### 1. Establish the base-preservation boundary

- [x] Record the exact base image digest and its RPM inventory before **any**
  Silverletter build steps, including hardware module compilation. Compare the
  final RPM set with that inventory; reject unintended loss of base packages.
  Normal dependency upgrades are allowed, with replacements reviewed.
- [x] Preserve the user-requested exclusions: `htop`, `nvtop`, and unused
  `hwloc-libs` remain removed. These are the only exceptions to the base RPM
  guard. Remove blanket autoremove from hardware compilation and defer its
  build-only cleanup until all compilation has finished.
- [x] Retain the existing explicit build/runtime separation and post-cleanup
  checks. Audit additional Silverletter build leftovers such as `yq`,
  `gdb-minimal`, and newly introduced headers/tools using the base inventory
  and their runtime consumers. Do not remove base-provided copies.
- [x] Record compressed registry size, layer sizes/count, installed additions,
  and build duration as the baseline. Use the same base digest for comparisons.

### 2. Download optional appearance components through Setup

- [x] Remove bundled optional MacTahoe/WhiteSur themes, icon/cursor packs, and
  the large theme source checkout from the image recipe. Keep the small paired
  wallpapers and ordinary default desktop settings if useful.
- [x] Have Setup fetch versioned upstream archives only when the user selects
  desktop/icon or Firefox styling. Prefer prebuilt theme assets and upstream
  installers with a user destination; do not compile themes in the deployed OS.
  Desktop appearance retains the existing four GTK/Shell choices and both
  icon packs using upstream's default variants. Firefox downloads only its
  source archive. Verify downloads before changing active settings.
- [x] Install to standard per-user paths such as
  `${XDG_DATA_HOME:-~/.local/share}/themes` and `.../icons`. Cache the selected
  upstream assets/helpers in user storage so repeat application and removal
  can work offline after the first successful download. Avoid a new background
  updater or package-management subsystem.
- [x] Preserve the existing style choices and upstream installation/removal
  behavior where practical. Update Setup text to explain the first download,
  and apply a style only after its assets are present. A failed download should
  leave the current appearance usable.
- [x] For an existing installation whose image-provided optional theme has
  disappeared, support reapplying it through Setup. Rely on stock appearance
  fallback rather than silently downloading at every login.
- [x] Drop theme build utilities only when introduced by Silverletter and no
  longer required. In particular, preserve base ImageMagick/printing support
  and system GTK/GI components needed by the setup app.
- [x] Validate fresh-user installation, repeated setup, failure/retry, appearance
  reset and Firefox install/removal using the recorded container/regression
  checks. The user confirmed appearance downloads and now reports both Intel
  deployments working. This code does not branch on MacBook model.

### 3. Use native OCI layer chunking first

- [x] Prototype the maintained
  [`rpm-ostree compose build-chunked-oci`](https://coreos.github.io/rpm-ostree/build-chunked-oci/)
  command against the local built image. Prefer it over reviving the commented
  legacy rechunk action or adding our own packing algorithm. Upstream lists
  the command among experimental features; validate its output before adoption.
- [x] Use `--bootc --format-version=2` with the original layer limit of
  64 for the first comparison. Format 2 is upstream's documented choice for
  reproducible parent-directory metadata. Keep ordinary/default gzip
  compression for the first chunking comparison.
- [x] Run the stock tool in an appropriate Fedora build container on the CI
  runners, with ordinary containers-storage/OCI transports. Prototype storage
  access and privileges before wiring it into publication. Keep the resulting
  workflow shared between x86 and ARM variants.
- [x] Reuse the previous image's packing plan through the tool's supported
  `--previous-build` option for matching 256-layer layouts; the first build must work without
  an existing tag. Do not add a custom layer map or custom size tuning.
- [x] Ensure original image configuration, architecture, bootc metadata,
  revision labels, and hardware artifacts are preserved. Inspect and lint the
  **repacked** image, publish it, and sign its final registry digest.
- [x] Compare successive builds and changed-content deployment to measure layer
  reuse and update transfer. The MacBook9,1 reused 61 of 65 layers and needed
  four (247.8 MB); both hosts verified the marker after reboot. This establishes
  layer reuse, not reuse of unchanged chunks inside a changed layer.
- [ ] Exercise rollback explicitly before promotion to main; it has not been
  reported as part of this test.

### 4. Evaluate zstd:chunked separately

OCI layer chunking groups files into reusable layers. `zstd:chunked` is a
compression format with chunk metadata inside a layer; these are complementary
mechanisms, not interchangeable steps. Recompression alone does not remove
files hidden in older image layers.

- [x] Check current support: the old bootc multi-frame decoding failure
  ([#2408](https://github.com/bootc-dev/bootc/issues/2408)) was closed by merged
  regression coverage in [#2503](https://github.com/bootc-dev/bootc/pull/2503)
  on 2026-09-30, after the composefs-rs decoder fix. Upstream tested both OSTree
  and composefs backends. The installed bootc 1.17.1 tag contains that merge;
  cached search results calling the bug open were stale.
- [x] Compare a native-chunked image pushed using stock Podman/Buildah
  `--compression-format=zstd:chunked`, retaining the normal compression level.
  Use OCI manifests, preserve chunk annotations, and verify the actual remote
  manifest. The experimental workflow now requests OCI output.
- [x] Publish the comparison as `slim-testing-zstd`, leaving `slim-testing`
  available for the gzip comparison. Adopt zstd:chunked in the testing pipeline
  after the successful MacBook9,1 trial; both integrated Intel images now build
  successfully and are reported working. ARM deployment remains unverified.
- [x] Record compressed sizes, changed-content update timing, layer reuse and
  successful rebooted deployment. A cold-cache full pull and explicit rollback
  were not measured; keep those as future checks instead of inferring them.

#### Future zstd:chunked work

Decision: leave the current testing pipeline unchanged for now. Keep the
256-layer target and default compression settings; no local builds or recompression
are needed for this follow-up.

- [x] Implement one compressed push followed by digest-preserving alias copies.
  `scripts/publish-image.sh` uses stock Podman and Skopeo, verifies compression
  before alias creation, checks every tag's exact manifest, and returns the
  published digest for signing only after verification succeeds. Lightweight
  command-level regression tests cover single-push behavior, immutable source
  selection, changed aliases and malformed/wrong-format inputs. Actual registry
  publication and elapsed-time validation remain pending on GitHub.
- [ ] Benchmark that publication change on GitHub. Measured GHCR push durations:

  | Run | Image / format | Push step |
  | --- | --- | ---: |
  | [347](https://github.com/networkoctopus/Silverletter/actions/runs/47557996134) | MacBook9 gzip | 1m 00s |
  | [348](https://github.com/networkoctopus/Silverletter/actions/runs/47559830359) | MacBook9 zstd comparison | 6m 19s |
  | [349](https://github.com/networkoctopus/Silverletter/actions/runs/47563384549) | MacBook9 testing zstd | 6m 51s |
  | [350](https://github.com/networkoctopus/Silverletter/actions/runs/47563782292) | x86 testing zstd | 6m 51s |

  In run 349 each tag push took about 3m 25s; in run 347 the first gzip
  push took 58s and the alias about 2s. This suggests repeated zstd compression,
  although the quiet push logs do not isolate CPU, transfer and registry time.
  The observed zstd/gzip push difference is about five to six minutes, not
  seconds. Do not promise that saving from a future optimization before testing.
- [x] Add an isolated Chunkah comparison to the existing manual workflow. Use
  branch `testing` and tag `testing-chunkah`; the same OS build is passed to
  both rechunkers, with no custom layer map. Both target 256 OCI layers. The native
  budget includes one OSTree metadata layer and 255 data layers. Both
  outputs run the image/runtime/hardware checks, and only Chunkah is selected
  for the comparison publication. Normal `testing` runs Chunkah alone.
  [Instructions and limitations](docs/chunkah-comparison.md) describe the
  measurement and deployment sequence.
- [x] Compare both tools on GitHub at 256 layers and select Chunkah for
  `testing`. Run 359 took 202 seconds for Chunkah and 811 for rpm-ostree
  including step overhead. MacBook9,1 booted the earlier comparison image.
- [ ] Verify the new `testing` image on both Intel Macs, including a
  changed-content update and rollback.
  Chunkah v0.7.1 is digest-pinned; its default uncompressed OCI-directory output
  avoids the intermediate gzip pass and archive piping. The documented plain
  image conversion removes embedded OSTree data and its two identifying labels;
  it does not change packages, drivers or the client's active bootc backend.
  Compare actual CI timings rather than promising a speedup. Avoiding the dated
  tag's second zstd push is independent of which rechunker is chosen.
- [ ] Recheck upstream support for direct zstd:chunked output from
  `rpm-ostree compose build-chunked-oci`. The inspected rpm-ostree 2026.3 CLI
  has no compression selector. Our `oci:` handoff generates gzip before Podman
  recompresses to zstd:chunked during publication. If supported direct output
  arrives, prefer it over maintaining a patched exporter. This would optimize
  build time; it does not enable client-side partial downloads by itself.
- [ ] If worthwhile, evaluate the documented `containers-storage:` output on
  GitHub. Upstream
  [export code](https://github.com/bootc-dev/bootc/blob/main/crates/ostree-ext/src/container/encapsulate.rs)
  sets `skip_compression` for that transport, but the implementation chooses
  fast gzip rather than eliminating gzip. Account for the extra handoff/storage
  work in our isolated tool container; do not assume it will be faster.
- [ ] Track bootc/OSTree backend support for reusing unchanged files/chunks
  **inside changed layers**, including the necessary local cache/storage.
  [Unified-storage work](https://github.com/bootc-dev/bootc/issues/20) is a
  useful upstream pointer; recheck its status when revisiting. The tested host
  uses the OSTree deployment backend. Decoding zstd:chunked and skipping whole
  unchanged layers do not establish optimized partial downloads. Existing
  published zstd:chunked images already carry chunk metadata, but the client
  must support the optimization and have reusable local content.
- [ ] Once a suitable client is available, measure actual network bytes for a
  controlled changed-layer update, alongside cold-cache pull, elapsed time,
  reboot and rollback. Layer sizes alone are not a wire-byte measurement.

#### Historical gzip/zstd comparison implementation

The existing **Build container image** workflow now selects a compression-only
comparison when its manual tag starts with `slim-testing-zstd`. Use branch
`slim-images`, variant `macbook9`, publish enabled, and tag
`slim-testing-zstd`. The ordinary `slim-testing` tag continues building gzip.

The comparison resolves the published variant's `slim-testing` tag to an
immutable registry digest, pulls that image, and skips base resolution, OS
compilation, and native rechunking. It preserves the source image's labels and
configuration, including its original source revision. Stock publication flags
select OCI and `zstd:chunked`, force the requested compression, and leave the
compression level at its default. No local image build or recompression is
needed for this phase. With publishing disabled, the comparison instead writes
an OCI layout on the GitHub runner and performs the same compression/content
checks, without creating a registry tag.

Before signing the final registry digest, verification checks every layer's
media type and zstd chunk annotations, the unchanged image config digest
(covering runtime settings and uncompressed layer identities), layer count,
and `ostree.components` packing annotations. The Actions summary records the
gzip source digest, comparison digest, compressed layer sizes, and size delta.
Only lightweight Python/manifest and workflow syntax checks were run locally;
the actual conversion and registry-format validation run on GitHub.

The first comparison run from `c82a7bb`
([Actions run 47550701454](https://github.com/networkoctopus/Silverletter/actions/runs/47550701454))
successfully pulled the gzip baseline, passed image validation, and published
both zstd comparison tags. It failed in post-publication verification because
our verifier incorrectly required the top-level JSON `mediaType` field. OCI
recommends that field but permits its omission
([manifest specification](https://github.com/opencontainers/image-spec/blob/main/manifest.md)).
The published artifact omits it, while retaining schema version 2, the OCI image
config descriptor, and 65 OCI zstd layers with chunk annotations.

The verifier now accepts the omitted optional field while continuing to reject
an explicitly wrong/null manifest type, wrong schema/config type, incorrect
layer compression, missing chunk metadata, changed image configuration, and
changed packing annotations. Checking the actual published manifests with the
corrected verifier passed: **2,897.8 MiB gzip versus 2,864.7 MiB zstd:chunked**,
a saving of **33.1 MiB (1.1%)** for the identical image. This is the compression
comparison, separate from the earlier slimming/repacking savings.

The published zstd manifest digest is
`sha256:de630470b1a613a733d01b69d8dc1a2ecc3613b3b6c2e573a76d124a719e6900`.
Signing was skipped in that initial failed run. Subsequent comparison run
[348](https://github.com/networkoctopus/Silverletter/actions/runs/47559830359)
and integrated testing runs 349/350 completed verification and signing. The
MacBook9,1 deployment and changed-content update passed, and both Intel Macs
are now reported working. No additional local image build or recompression
was performed for these registry tests.

After a successful published comparison, the MacBook9,1 switch command is:

```sh
sudo bootc switch ghcr.io/networkoctopus/silverletter-macbook9:slim-testing-zstd
sudo systemctl reboot
```

To return to the gzip tracking tag, use the same commands with `slim-testing`.
Because this first comparison preserves the image contents, bootc may reuse
already-installed content. A successful switch alone therefore does not prove
that new multi-frame compressed data was decoded; check the pull results and
exercise a later update containing new data before declaring that path tested.

#### Changed-content update probe on both branches

Use the [brief per-host recording instructions](docs/bootc-update-comparison.md)
to save update output and elapsed time on each Mac.

The same small, nonfunctional file is now added by the shared Setup packaging
step on `main` and `slim-images`, for every image variant:

```text
/usr/share/silverletter/update-probe.txt
silverletter-update-probe-v1
```

No package, driver, runtime, power setting, or compression change accompanies
this marker. Lightweight checks confirm identical bytes on both branches,
correct installation to a temporary directory, and inclusion of the shared
packaging step by all three Containerfiles. No local image builds were run.

1. The `main` push starts the normal `latest` builds. Wait for successful
   publication before updating the Mac tracking `silverletter:latest`.
2. On `slim-images`, first run the `macbook9` build with publishing enabled and
   tag **`slim-testing`**, to incorporate the new file into the gzip source.
3. After that succeeds, run the same workflow with tag **`slim-testing-zstd`**.
   Recompressing the previous gzip image alone would not include the new file.
4. On each Mac, record its current/target image digest, then run
   `sudo bootc update` and retain the reported download/layer sizes and staging
   time. Reboot when ready and verify:

   ```sh
   cat /usr/share/silverletter/update-probe.txt
   ```

Record software versions and transfer results without committing raw logs or
host-specific identifiers. Keep the marker until both machines have completed
the test; removing it in a later ordinary update is sufficient cleanup.

This compares the complete update paths on the two machines. `main` remains
Fedora 44 with its ordinary publication method; `slim-images` uses Fedora 45,
slimmer additions, native layer chunking and the zstd comparison tag. Different
hardware, branches, caches and any refreshed upstream inputs mean the measured
difference cannot be attributed solely to compression. The identical-image
gzip/zstd registry comparison above remains the controlled compression result.

#### Client compatibility before changing compression

Use this checklist when asking Codex on another Mac whether its **currently
booted deployment** can consume a future `zstd:chunked` image. Start with a
read-only assessment; there is no need to switch images or reboot to collect
the version information.

```sh
bootc --version
rpm -q bootc ostree rpm-ostree
bootc status
if test -f /run/ostree-booted; then
    printf '%s\n' 'OSTree booted deployment detected'
fi
```

- Record the current image variant, client versions, and bootc backend. An
  overlay/composefs root mount alone does **not** establish that bootc uses its
  newer composefs backend; an OSTree deployment can also use composefs for its
  root filesystem. Investigate the backend if the check above is inconclusive.
- The MacBook9,1 host checked on 2026-12-05 runs bootc **1.17.1**, OSTree
  **2026.4**, and rpm-ostree **2026.3**, using the OSTree deployment backend.
  This is a known-capable reference for testing, **not a universal minimum
  version**: older OSTree clients or distribution builds with backported fixes
  may also work. Assess the actual backend and packaged dependencies before
  declaring an older version incompatible.
- The running client must download and decode the destination image before
  the destination's bundled bootc can run. If that client's support is uncertain
  or insufficient, first update through a compatible **gzip** image, reboot
  into that deployment, and then reassess before switching to zstd.
- As checked on 2026-12-05, Fedora lists bootc 1.17.1 in its stable repositories
  for Fedora 43, 44, and 45 ([Fedora package overview](https://packages.fedoraproject.org/pkgs/bootc/bootc/)).
  Availability is not proof of installation: pinned or older bootc images can
  still contain an older client. Check the Air and Asahi deployments directly.
- Report two separate conclusions: **can decode/install the format**, and
  **can benefit from partial downloads/reuse within a changed layer**. The first
  does not prove the second. A successful `podman pull` also does not by itself
  validate bootc's deployment path.
- For an actual deployment test, confirm that the published OCI manifest has
  zstd layers and the `zstd:chunked` annotations. Ensure the test reads a new
  compressed layer rather than only reusing existing content, then verify the
  files after reboot and test rollback. Upstream's
  [regression test](https://github.com/bootc-dev/bootc/pull/2503) describes why
  exercising multiple frames matters.
- Keep `slim-testing` as the gzip baseline and use `slim-testing-zstd` for the
  comparison. The tag now selects the GitHub-only recompression path described
  above; the comparison still needs to be run and deployed. Keep the regular
  `testing`/`latest` compression unchanged
  until the supported clients and deployment paths have been validated.
- Commit only the capability summary and relevant software versions. Do not
  commit raw host logs, serial numbers, MAC addresses, SSIDs, or device UUIDs.

### Historical slim-images build instructions

These instructions describe the earlier experimental tags. For current builds,
use branch `testing`, publish enabled and tag `testing`, as documented above.

The manual workflow already accepts any branch and a tag. On this branch its
tag default is `slim-testing`; publishing remains off by default.

| Variant | Experimental image |
| --- | --- |
| x86 | `ghcr.io/networkoctopus/silverletter:slim-testing` |
| macbook9 | `ghcr.io/networkoctopus/silverletter-macbook9:slim-testing` |
| asahi | `ghcr.io/networkoctopus/silverletter-asahi:slim-testing` |

Choose branch `slim-images`, the required variant, publish enabled, and tag
`slim-testing`. Verify the mirrored commit before starting a GitHub build.
Leave `latest` and `testing` untouched. After the implemented image has passed
local checks and a registry build, the MacBook9,1 test command will be:

```sh
sudo bootc switch ghcr.io/networkoctopus/silverletter-macbook9:slim-testing
# Reboot when ready, then validate the deployment.
```

- [x] Inspect a local build before pushing implementation changes, following
  the established workflow. Run base-RPM preservation, bootc lint, Toshy and
  setup UI checks, uupd validation, and existing hardware checks.

### Local implementation results (2026-12-05)

- User booted the successful gzip build and reported that the system appears
  to work, including downloading the optional macOS appearance through Setup.
  Toshy needed a manual uninstall/reinstall to work. Treat this as an open
  upgrade/activation issue, rather than an expected requirement for every
  image update. The user setup helper supports reapplying installation without
  uninstalling, while the initial-setup service runs only for unfinished setup.
  Investigate prior user-service paths/runtime links and logs if reproducible;
  the repaired state alone does not identify a cause. Keep this investigation
  separate from the compression comparison, which preserves image contents.

- The full Fedora 45 MacBook9,1 build passed bootc lint (14 checks, one skip).
  A separate read-only inspection passed original-base RPM preservation,
  Toshy bindings/GUI/dependency checks, native XKB/Wayland calls, Setup UI
  imports, uupd payload/loadable-schema checks, and the complete hardware and
  initramfs validator. All 1,630 original base package names are preserved
  apart from the three explicitly approved exclusions.
- The explicit final cleanup removes 53 build RPMs (488.2 MiB of installed
  payload). This includes kernel development packages already removed by the
  old recipe. Compared with the prior inspected image, 35 more RPMs are absent
  (72.5 MiB). Three small build dependencies remain newly installed after
  dropping blanket autoremove: `bison`, `flex`, `libzstd-devel` (4.5 MiB in
  total). Audit their consumers before a further cleanup pass.
- Keep `flatpak-builder` and its `debugedit`, binutils, and `gdb-minimal`
  dependency chain. Removing the latter would cascade into Flatpak Builder.
  Preserve base ImageMagick and its printing/accessibility consumers.
- Before chunking, Podman reports 8,035.9 MiB across 262 image layers versus
  8,296.2 MiB for the prior image, a reduction of 260.3 MiB. This is aggregate
  uncompressed image-layer data, not a registry transfer or deployed disk
  measurement. The icon-directory block estimates above overstate unique
  file bytes and must not be added to this measured reduction.
- The original-image native chunking prototype produced 65 layers (64 data
  chunks plus metadata), preserved container configuration, and passed bootc
  lint. Its gzip manifest reports 3,005.7 MiB of compressed layer payload.
- The Python regression suite passes 16 tests, and hardware-gating and shell/
  workflow syntax checks pass. The downloader tests cover cache reuse while
  offline, checksum rejection, corrupted-cache repair, safe extraction, and
  repeat preparation of Firefox helpers.
- A disposable, network-disabled container with a fresh user passed the real
  Setup backend's desktop/Firefox installation, repeated desktop installation,
  Adwaita reset, Firefox removal, and Firefox reapplication. All downloads were
  preseeded from the pinned, verified archives; no existing host settings were
  touched. The test supplies a terminal type and explicit upstream target user
  because a container's `logname` and terminal differ from a GNOME login.
- The chunking wrapper uses a disposable Fedora tool container and ordinary
  OCI/container-storage transports rather than sharing the runner's Podman
  database. Large temporary archives use disk-backed `/var/tmp` by default
  (or `TMPDIR`), avoiding the host's small `/tmp` quota. Allow substantial free
  disk space for the input archive, container store, temporary OSTree repo,
  and output image while repacking.
  Its storage and temporary repository use isolated disk bind mounts; native
  output goes directly to OCI. Cleanup runs in Podman's user namespace so it
  can remove files owned by container users. The rootless cleanup permission
  check passed. The first-build path successfully accepts an unchunked source
  through the native `--previous-build` option without requiring a registry tag.
- Final local slim-image repacking completed with 65 layers. The repacked
  image passed the full read-only test suite, including bootc lint (14 checks,
  one skip), base RPM preservation, Toshy, Setup, uupd, and the hardware and
  initramfs validator. Seven SHA-256 comparisons confirmed that the custom
  modules, initramfs, and audio configuration are byte-for-byte unchanged.
- The local repacked gzip manifest contains 2,806.4 MiB of layer payload.
  Published `testing` at `f5b0bdb` contains 3,717.1 MiB; the local result is
  910.7 MiB (24.5%) smaller.
  Both comparisons share the same initial 259 base/build layers. Confirm the
  actual published slim manifest after the next registry build; these figures
  do not measure incremental transfers or deployed disk usage.
- Logs are under the sibling `.toshy-packaging` directory:
  `macbook9-slim-build.log`, `slim-image-check.log`,
  `slim-appearance-integration.log`, and `slim-chunk-final-build.log`.
  The local source image is `localhost/silverletter-macbook9:slim-check`;
  the repacking target is `localhost/silverletter-macbook9:slim-chunk-check`.
- The first GitHub run at `63b31ef` completed native OCI generation, then failed
  importing it with the runner's host Skopeo (`Error during unshare(...):
  Operation not permitted`). This matches the known Ubuntu 24.04 host Skopeo
  AppArmor/user-namespace issue ([runner-images #10443](https://github.com/actions/runner-images/issues/10443)).
  The handoff now uses stock `podman pull oci:...` and `podman tag`. A small
  real-image regression check exercises this same import function on each CI
  runner before the full OS build and verifies complete configuration/layer
  identity. No runner security-policy changes are needed. Start a **new** run
  on `slim-images`; rerunning the failed run would reuse its old commit.
- [x] Complete registry builds and physical deployment acceptance for both
  Intel variants. Both Macs are reported working; existing hardware artifacts
  remain protected by build checks. No new individual peripheral test results
  or ARM validation are implied.
- [x] Verify changed-content update and reboot on the comparison hosts; both
  verified the marker. Explicit rollback remains open above.
- [x] Compare registry size, build/push time and update elapsed time sufficiently
  to adopt the current pipeline on testing. Retain the zstd pipeline for now;
  actual wire-byte/partial-download measurements remain future work.

## Toshy build dependency cleanup

- [x] Separate build-only packages from runtime dependencies in
  `build_files/packages.yml`.
- [x] Review removal of `gcc`, `cairo-devel`, `cairo-gobject-devel`, `dbus-devel`,
  `gobject-introspection-devel`, `libjpeg-turbo-devel`, `libxkbcommon-devel`,
  `python3-devel`, `systemd-devel`, `wayland-devel`, and
  `wayland-protocols-devel` after all image compilation finishes. The explicit
  build set also includes the related font development packages and libtool.
  Packages present before dependency installation are preserved.
- [x] Remove newly installed system `python3-pip`; the packaged Toshy runtime
  has its own pip.
- [x] Retain the native runtime libraries and typelibs used by the compiled
  Python bindings. Keep system `python3-gobject` for the setup app,
  `python3-tkinter`, AppIndicator support, VTE, terminal logging, and input-access
  utilities. Git and patch remain available as shared tools.
- [x] Inspect DNF's removal transaction and explicitly retain runtime RPMs.
  DNF cannot track dependencies of the pip-installed runtime; avoid blanket
  autoremove or removal of the entire Toshy dependency group. The build rejects
  any removal outside the explicit candidate set.
- [x] Run `build_files/toshy/check-runtime.py` with the image's Toshy Python
  **after cleanup**, plus system Python imports for the setup UI. Passed in
  Fedora 44 and Fedora 45 x86_64 container tests.
- [x] Measure removed package payload: 16 packages, 161.3 MiB on
  Fedora 44 and 162.9 MiB on Fedora 45. These are uncompressed installed sizes,
  not measurements of compressed image download savings.
- [x] Validate activation and the tray icon after booting the image with build
  dependency cleanup. Reported working on `f5b0bdb`; the keymapper and session
  monitor are active and the tray process is running.
- [ ] Manually smoke-test the preferences dialog on the cleaned deployment;
  its GTK imports have passed, but opening the dialog was not part of the audit.

Package installation and cleanup currently share one Containerfile `RUN`, so
new build packages can be removed before that layer is committed. A separate
builder stage is an alternative if useful later.

## Toshy tray icon

- [x] Resolved after logging out and back in following activation. Keyboard
  remapping and the tray icon were reported working; no additional fix was
  needed. GNOME's AppIndicator extension was already enabled and active.

## Toshy activation after the slim-image upgrade

The user reported that uninstalling and reinstalling restored Toshy after
booting the gzip slim image. This is not established as an expected migration
requirement, and the cause remains unconfirmed.

Read-only inspection on 2026-12-05 found:

- `~/.local/state/silverletter/initial-setup.log` is currently **zero bytes**.
  The backend unconditionally truncates that file at the start of each setup
  invocation (`: > "$LOG_FILE"`), including operations unrelated to Toshy.
  Earlier installer output is therefore unavailable in the current file;
  it cannot explain the original failure or show which repair step helped.
- No separate installer log, including rotated `.log` files, was found in the
  checked Toshy config/state/cache locations. No raw host logs are committed.
- The current-boot journal for `toshy-config.service` and
  `toshy-session-monitor.service` shows startup from the shared image runtime,
  stop/start cycles, and no failure messages in those units. Both units now
  report `active/running`, `Result=success`, and exit status zero.
- The journal includes the previously observed Python 3.15 `i3ipc` warnings
  about `break` inside a `finally` block. These warnings do not prevent the
  services from starting and are not evidence of this reported failure.
- The current runtime link points to `/usr/lib/toshy/runtime`. The saved
  `previous-runtime-link` in the available setup backup already points there
  too, so a change from a legacy runtime target is not demonstrated as the
  explanation. Earlier service-file/configuration problems remain possible.

- [ ] Preserve setup-log history: use per-run output logs or rotate the previous
  log before truncating it. Preserve output-only terminal logging and private
  file permissions; do not record hidden password input.
- [ ] On recurrence, capture the failing state and scoped user journal before
  repairing it. Check user-service executable paths, runtime links, session/input
  access, and GNOME integration, then test Setup's install/repair action without
  first uninstalling. A healthy post-repair state alone cannot establish cause.
- [ ] Verify a subsequent image update keeps Toshy working without reinstalling
  before promoting the slim-image changes. The zstd comparison preserves the
  gzip image's contents and is a separate investigation.

## uupd indicator packaging

- [x] Replace the raw TypeScript source installation with a built extension.
  The previous GNOME 51 package contained `extension.ts` but no `extension.js`;
  GNOME reported **Missing extension.js** because packaging skipped compilation.
- [x] Install the prebuilt `uupd-indicator.shell-extension.zip` from upstream's
  [v2 release](https://github.com/Vyachean/uupd-indicator/releases/tag/v2),
  verifying its checksum and manifest. This release is explicitly a
  **prerelease/test release** targeting GNOME Shell 51, from the same commit
  currently pinned by the image (`6effd6c497ab7153dd41f64fd355ba8712ea63f7`).
  The ZIP and `release.json` have pinned SHA-256 checksums, and the manifest's
  identity, version, commit, asset name, and supported Shell are checked.
- [x] Preserve the compatible JavaScript source revision for GNOME 50.
- [x] Add build validation for JavaScript entrypoints, relative imports,
  metadata, supported Shell version, and loadable compiled schemas. Both
  extension variants passed payload/schema checks.
- [x] Verify extension activation on the deployed image. Reported working on
  `f5b0bdb`; GNOME reports the extension enabled and active.
- [x] Verify the installed deployment-status provider: it returns `clean`
  through the rpm-ostree D-Bus fallback when the unprivileged bootc probe fails.
- [ ] Observe update activity and the restart-required indicator during an
  actual update/staged deployment, and smoke-test preferences.

The live GNOME Extensions catalog search returned no uupd listing during this
investigation. The v2 GitHub release provides a concrete packaged alternative;
an absent stable/latest release does not mean this prerelease is unavailable.

## Local validation

- Full Fedora 45 MacBook9,1 image build completed; bootc lint passed 14 checks
  with one skipped.
- Inspection of the saved image with a read-only root filesystem passed Toshy
  runtime/GUI imports, native XKB keymap creation, Wayland binding lookup, and
  uupd payload/schema validation. The removed packages were confirmed absent,
  and the pinned audio/Bluetooth module markers were intact.
- Fedora 44 x86_64 cleanup/runtime checks passed, and the GNOME 50 extension
  payload/schema was also validated. A full Asahi/ARM image build was not run
  locally.
- User migration and extension payload regression tests passed (ten tests).
- The local image was inspected without switching the host deployment.

## Deployed validation: f5b0bdb

Checked after deployment on 2026-12-05:

- Booted image metadata confirms commit `f5b0bdba8811a5492ed7eedf52a925088a41034d`.
- No failed system or user units. The uupd timer is active; the update service
  is idle with a successful result.
- Toshy is running from `/usr/lib/toshy/runtime`, and its runtime/GUI imports,
  pip dependency check, setup UI imports, and uupd payload/schema checks pass.
- All 16 removed build packages remain absent; the deployment records 162.9 MiB
  of removed installed package payload.
- No Toshy errors were found in the scoped current-boot logs. The i3ipc
  dependency emits Python 3.15 `SyntaxWarning` messages for `break` inside a
  `finally` block. This is non-blocking; the i3 backend is not used by GNOME.
- The uupd indicator logs `bootc status check failed: bootc failed` because its
  first probe runs without root privileges. Running the installed provider as
  the desktop user confirms a successful `clean` result from rpm-ostree D-Bus.
  No privilege or policy changes are needed for this fallback.

## Further image pruning: candidates, not approved removals

These are rough observations from the inspected local image. Keep feature
requirements and RPM dependency chains under review before removing anything.
The new project above explicitly excludes removals from the Fedora/Silverblue
base, including language/font/firmware reductions in this historical inventory.

| Area | Approximate observed size | Follow-up |
| --- | ---: | --- |
| Remaining build tools/headers, theme sources, Toshy packaging tools and Intel GPU diagnostics | 172 MiB | Audit `yq`, `gdb-minimal`, binutils, remaining development packages and autotools; retain diagnostics if wanted. |
| Both optional MacTahoe/WhiteSur icon collections | 425 MiB | Consider deduplication or fewer style choices. This figure is allocated file blocks in the local container, not unique content or guaranteed bootc savings. |
| Language packs and CJK fonts | 454 MiB | Select supported languages/fonts explicitly if reducing coverage is acceptable. |
| Listed NVIDIA, Intel Wi-Fi, Atheros and AMD GPU firmware | 242 MiB | Consider only for a specific hardware variant, preserving required graphics, Broadcom and external-device support. |
| **Sum of the discussed estimates** | **1,293 MiB (~1.26 GiB)** | Not a measurement of achievable download or deployed disk savings. |

- [ ] Audit additional build remnants before extending the explicit cleanup
  list. `binutils` has a dependency relationship with `debugedit`; ImageMagick
  is required by the installed braille printer application. Do not remove
  either blindly as a build-only package.
- [ ] Package only the MacTahoe Firefox assets/helpers needed by setup. The
  retained source checkout is about 23 MiB; the Firefox subtree is about
  1.4 MiB. Verify install/removal of Firefox styling before pruning other source.
- [ ] Assess deduplication of identical icon files. About 54.1 MiB of duplicate
  file content was found; this is a subset of the icon collection estimate,
  not an additional saving. Bootc content storage may already share data.
- [ ] Consider removing pip/setuptools/wheel/packaging from Toshy's runtime
  (about 23 MiB) only after replacing the current pip-based validation.
- [ ] Decide separately whether to reduce icon choices, language/font coverage,
  optional GPU diagnostics, or firmware coverage.

The 162.9 MiB already removed is excluded from the additional candidate total.
The estimate mixes RPM payload sizes and directory usage and should not be
treated as an exact or additive prediction of physical storage savings.

## Image layers and rechunking

- [x] Inspect the original pipeline: Buildah previously pushed directly to GHCR
  with the legacy rechunker commented out.
- [x] Adopt the maintained rpm-ostree rechunker with automatic package grouping on
  testing, preserving configuration and hardware support. Main is unchanged.
- [x] Record compressed image sizes and changed-content update results after
  slimming/repacking. Silverletter build dependencies are removed within their build `RUN`,
  and optional appearance assets are downloaded through Setup. Results and
  remaining zstd optimizations are documented above.

## Promotion to main

- Intel images now track Fedora 45. Asahi remains Fedora 44.
- Normal `latest` and `testing` builds use Chunkah alone at 256 layers.
  `testing-chunkah` retains the side-by-side comparison.
- Keep main's concise README with updated Fedora and optional appearance
  descriptions. Retain the detailed build findings in this roadmap and docs.
- Preserve main's newer Buildah action pin and the compress-once publisher.
- Unified storage and partial-pull experiments were local host changes.
  They are not enabled in the images. GHCR rejected partial requests in the
  host test, which was reverted. Quay range probes succeeded, but a full
  Silverletter partial-pull test and any additional registry are deferred.
- Verify the post-merge `latest` builds and deployments. Keep `testing` aligned
  with the merged main branch.


## Asahi Fedora 45 and scheduled testing updates

- Asahi now selects the upstream Fedora 45 Silverblue base. This promotes
  directly at the user's request; a Fedora 45 Asahi build and physical
  deployment have not yet been validated.
- Twice-weekly schedules build all three variants from both main and testing,
  publishing latest and testing respectively. Each job checks out its branch
  and records the actual source revision in image labels.
- Automatic builds on code pushes are disabled at the user's request.
  Manual builds and PR validation remain available. Concurrent publication is
  coordinated per branch, variant and tag.
- README uses the production Asahi latest tag and documents the schedule.


## Renovate configuration

- Root `renovate.json` is the single repository config. Remove the shadowed
  `.github/renovate.json5` and its inactive automerge rules.
- Dependency PRs target main and require manual merging. Testing receives code
  changes through branch synchronization; its scheduled builds still refresh
  the selected Fedora base independently.
- Fedora release selection for Silverblue, matching akmods and Asahi is managed
  manually. Image builds resolve fresh digests for the selected release.
- A regex manager tracks the Chunkah tool image version and its pinned
  multi-architecture digest in `scripts/chunkah-image.sh`. GitHub Actions
  dependencies continue using Renovate's standard manager.


## ISO build diagnostics and builder maintenance

- The December 13 ISO run 25 failed when RPM read a checksum-named input
  while building the installer environment. The previous successful run 24
  used the same Silverletter image and matching package/build pipeline hashes,
  but a different builder container. A builder regression or input-cache
  problem remains a hypothesis, not a confirmed root cause.
- Remove the deprecated bootc-image-builder action and invoke the maintained
  image-builder package's compatibility entrypoint directly. Keep Anaconda
  configuration, Btrfs and kickstart behaviour unchanged.
- The replacement image-builder-action does not accept our existing config;
  it requires a separately prepared Anaconda installer container. That larger
  installer migration is deferred.
- On failure upload build/pull logs, exact source and builder image metadata,
  and generated manifest/osbuild JSON files. Retain diagnostics for 14 days.
- A fresh GitHub ISO build against the current Fedora 45 latest image is still
  required to verify the workflow and determine whether the failure repeats.


## Intel installer variants

- Monthly ISO runs build MacBookAir7,1 and MacBook9,1 in separate amd64 jobs.
  Runs are scheduled for the first day of the month at 03:00 UTC.
  Manual runs can select all, x86 or macbook9. Asahi remains switch-only.
- Select the matching container payload and generate its kickstart update
  source from the shared installer config. Keep hardware variants separate
  through artifact names, diagnostic names and optional S3 destination paths.
- README lists the per-model artifact names. Download links lead to the same
  workflow because scheduled runs contain both variants.
- Full ISO builds and physical installer validation remain outstanding.


## Firefox browser availability

- Explicitly install the Firefox RPM in all variants, restoring the browser
  omitted by the newer upstream desktop base. Require its RPM during package
  installation and its executable in the final-image checks.
- Retain the existing native-profile styling integration and homepage fix.
  This does not migrate or remove existing Flatpak Firefox profiles or change
  an existing user's preferred browser.
- Verify browser launch and optional styling after the next image deployment.


## Titanoboa Intel installer migration

- Replace the legacy RPM-generated anaconda-iso flow with a pinned Titanoboa
  action and a separate temporary installer Containerfile for each Intel model.
- Preserve the exact published production payload, verified by image ID, while
  adding live-boot modules, Anaconda, GNOME live-session setup and EFI staging
  solely to the temporary environment. Retain the production kernel/modules.
- Derive live kernel arguments from the model's kargs.d files. Include a basic
  graphics boot entry. Keep disk selection interactive and production updates
  tracking the model's original latest reference.
- Keep monthly/manual builds, distinct artifacts/checksums and failure logs.
  See [implementation and validation](docs/intel-installers.md).
- Full GitHub builds, VM installation and physical USB validation are pending.


### Installer validation runtime fix

Both Intel installer containers built successfully in the failed ISO run, including
production-payload import. Validation failed when nested Podman attempted its
user-namespace pause process inside a container without CAP_SYS_ADMIN.
Granting that capability and using a temporary /run cleared the pause-process
failure. The next MacBook9 run built the installer successfully but failed
validation when nested Podman prepared overlay mounts (permission denied).
Run the temporary validation container privileged to lift the remaining outer
mount restrictions. Keep the payload identity check and temporary /run.
Local disposable Fedora 45/Podman 6.2.1 nested import and image-ID inspection
passed with both permission settings. The Ubuntu runner's mount denial was
not reproduced locally. The subsequent GitHub run passed privileged validation
for both Intel models.

### Installer kernel selection

The next MacBook9 ISO assembly failed when Titanoboa's wildcard copy found
initramfs.img files for both 7.3.8 and 7.3.9. Remove stale vmlinuz/initramfs.img
files only from the temporary live environment, selecting the kernel-core RPM's
version and retaining module directories and the original embedded payload.
Validate exactly one matching boot-file pair before starting Titanoboa.
Regression tests cover stale boot-file removal, module/payload preservation and
refusing to prune when the selected kernel image is missing. ISO assembly
subsequently passed for both models; publication and installation tests remain
outstanding.

### Installer output staging

The next GitHub run successfully assembled both Intel ISOs, confirming the
single-kernel correction. Checksum generation then failed because the pinned
Titanoboa action resolved its destination in its own directory. Stage each
ISO from the action's reported iso-dest output into the workspace output
directory before generating and verifying SHA-256 checksums. Both artifact
and S3 uploads continue using that directory. A complete publishing run and
installation tests remain outstanding.
