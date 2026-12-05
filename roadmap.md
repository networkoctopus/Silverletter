# Roadmap

Follow-ups from Fedora 45 testing. Implementation and container checks are
recorded below; deployment checks remain open until tested after boot.

## Next project: slimmer additions and standard image chunking

Status: **plan and isolated build tag prepared; the image-content and chunking
changes in this section are not implemented yet**. Work starts from `f5b0bdb`
on branch `slim-images`. Keep implementation in small, separately testable
commits, with the same shared behavior for all image variants.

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

- [ ] Record the exact base image digest and its RPM inventory before **any**
  Silverletter build steps, including hardware module compilation. Compare the
  final RPM set with that inventory; reject unintended loss of base packages.
  Normal dependency upgrades are allowed, with replacements reviewed.
- [ ] Restore existing base removals: the inspected Fedora 45 image lacks
  `htop`, `nvtop`, and `hwloc-libs` from its base. Audit the explicit removals in
  `15-packages.sh` and blanket autoremove in `10-kmods.sh`; cleanup must apply
  only to additions needed for building, not to the underlying desktop.
- [ ] Retain the existing explicit build/runtime separation and post-cleanup
  checks. Audit additional Silverletter build leftovers such as `yq`,
  `gdb-minimal`, and newly introduced headers/tools using the base inventory
  and their runtime consumers. Do not remove base-provided copies.
- [ ] Record compressed registry size, layer sizes/count, installed additions,
  and build duration as the baseline. Use the same base digest for comparisons.

### 2. Download optional appearance components through Setup

- [ ] Remove bundled optional MacTahoe/WhiteSur themes, icon/cursor packs, and
  the large theme source checkout from the image recipe. Keep the small paired
  wallpapers and ordinary default desktop settings if useful.
- [ ] Have Setup fetch versioned upstream archives only when the user selects
  desktop/icon or Firefox styling. Prefer prebuilt theme assets and upstream
  installers with a user destination; do not compile themes in the deployed OS.
  Download only the selected preset's assets/variants where upstream supports
  that choice. Verify downloads before changing active settings.
- [ ] Install to standard per-user paths such as
  `${XDG_DATA_HOME:-~/.local/share}/themes` and `.../icons`. Cache the selected
  upstream assets/helpers in user storage so repeat application and removal
  can work offline after the first successful download. Avoid a new background
  updater or package-management subsystem.
- [ ] Preserve the existing style choices and upstream installation/removal
  behavior where practical. Update Setup text to explain the first download,
  and apply a style only after its assets are present. A failed download should
  leave the current appearance usable.
- [ ] For an existing installation whose image-provided optional theme has
  disappeared, support reapplying it through Setup. Rely on stock appearance
  fallback rather than silently downloading at every login.
- [ ] Drop theme build utilities only when introduced by Silverletter and no
  longer required. In particular, preserve base ImageMagick/printing support
  and system GTK/GI components needed by the setup app.
- [ ] Test fresh-user installation, repeated setup, failure/retry, appearance
  reset, Firefox install/removal, and persisted user-installed themes across
  an image update. This code must not branch on MacBook model.

### 3. Use native OCI layer chunking first

- [ ] Prototype the maintained
  [`rpm-ostree compose build-chunked-oci`](https://coreos.github.io/rpm-ostree/build-chunked-oci/)
  command against the local built image. Prefer it over reviving the commented
  legacy rechunk action or adding our own packing algorithm. Upstream lists
  the command among experimental features; validate its output before adoption.
- [ ] Use `--bootc --format-version=2`; leave the maximum layer count at its
  standard default of 64. Format 2 is upstream's documented choice for
  reproducible parent-directory metadata. Keep ordinary/default gzip
  compression for the first chunking comparison.
- [ ] Run the stock tool in an appropriate Fedora build container on the CI
  runners, with ordinary containers-storage/OCI transports. Prototype storage
  access and privileges before wiring it into publication. Keep the resulting
  workflow shared between x86 and ARM variants.
- [ ] Reuse the previous image's packing plan through the tool's supported
  `--previous-build` option when available; the first build must work without
  an existing tag. Do not add a custom layer map or custom size tuning.
- [ ] Ensure original image configuration, architecture, bootc metadata,
  revision labels, and hardware artifacts are preserved. Inspect and lint the
  **repacked** image, publish it, and sign its final registry digest.
- [ ] Compare two successive builds to measure layer reuse and update transfer,
  not just the first full image size. Verify pull, switch, update and rollback
  on the experimental tag before considering promotion.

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
- [ ] Compare a native-chunked image pushed using stock Podman/Buildah
  `--compression-format=zstd:chunked`, retaining the normal compression level.
  Use OCI manifests, preserve chunk annotations, and verify the actual remote
  manifest. The existing workflow currently requests Docker-format output.
- [ ] Publish the comparison as `slim-testing-zstd`, leaving `slim-testing`
  available for the gzip comparison. Test the consumer versions/backends used
  by every supported variant before selecting a common publishing default.
- [ ] Measure full pull, incremental pull, rebooted deployment and rollback.
  Decoding support does not prove file-level partial-download savings on an
  OSTree-backed deployment. Upstream's
  [unified-storage work](https://github.com/bootc-dev/bootc/issues/20) remains
  open; do not assume Podman pull optimizations automatically apply to bootc.

### Build, deployment, and acceptance

The manual workflow already accepts any branch and a tag. On this branch its
tag default is `slim-testing`; publishing remains off by default. This plan
commit does **not** make a smaller or rechunked image yet.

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

- [ ] Inspect a local build before pushing implementation changes, following
  the established workflow. Run base-RPM preservation, bootc lint, Toshy and
  setup UI checks, uupd validation, and existing hardware checks.
- [ ] Recheck hardware artifacts across image variants. Physical testing must
  cover the existing audio/suspend, keyboard/trackpad, Wi-Fi/Bluetooth and
  camera behavior; slimming must not change their modules, firmware or rules.
- [ ] Verify `bootc update` between experimental builds and rollback to the
  previous deployment. Do not switch a running host or promote a tag
  automatically as part of packaging tests.
- [ ] Compare size, build time, download time and bytes transferred before
  choosing whether native chunking and zstd:chunked justify adoption. Prefer
  the simpler path when the measured benefit is negligible.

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

- [x] Confirm current publication behavior: Buildah builds the image and pushes
  directly to GHCR. The rechunk/reload steps in `.github/workflows/build.yml`
  are commented out.
- [ ] Evaluate a current bootc-compatible flattening/repacking/rechunking
  workflow before changing publication. The commented legacy template has
  not been enabled or validated for these images.
- [ ] Measure compressed image size and update transfers after any proposed
  pruning/repacking change. Deleting files inherited from the base can leave
  their bytes in lower OCI layers; removing our additions within their build
  `RUN` does not have that same lower-layer problem.
