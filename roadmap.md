# Roadmap

Follow-ups from Fedora 45 testing. Implementation and container checks are
recorded below; deployment checks remain open until tested after boot.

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
- [ ] Validate activation, preferences, and the tray icon after booting the
  image with build dependency cleanup.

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
- [ ] Verify extension activation, update activity, restart-required state, and
  preferences on the deployed image.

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
