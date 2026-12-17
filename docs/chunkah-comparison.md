# Compare rechunkers on GitHub

Use the existing **Build container image** workflow on branch **`testing`**.
Choose your variant and one of these tags:

| Tag | What runs | Published result when publish is enabled |
| --- | --- | --- |
| `testing` | OS build, rpm-ostree rechunking, validation | Normal testing image |
| `testing-chunkah` | One OS build, both rechunkers, validation of both results | Chunkah comparison image only |

Keep **publish** off for a validation-only run, or enable it to produce the
comparison image for deployment. No local build or recompression is required.
The comparison does not overwrite `testing` or `latest`.

Both rechunkers use the exact same locally built image in that run. The native
rechunker uses the ordinary `testing` image as its previous packing-plan source
when available. Chunkah uses its own default packing algorithm with a
**256-layer maximum**, matching Bazzite and Aurora. The native baseline retains
its default 64-layer maximum plus an additional OSTree metadata layer. This
compares the two configured pipelines, rather than isolating the rechunking
algorithm at an equal layer budget. No custom component assignments, thread
counts or compression levels are introduced.

Chunkah v0.7.1 is pinned by its amd64/arm64 index digest in
`scripts/chunkah-image.sh`. It mounts the source image read-only and writes an
**uncompressed OCI directory**, avoiding an archive pipe and intermediate gzip.
Following [upstream's bootc instructions](https://github.com/coreos/chunkah/tree/v0.7.1#compatibility-with-bootable-bootc-images),
the result is a plain bootc image: embedded `/sysroot/` contents and the
`ostree.commit` / `ostree.final-diffid` labels are removed. Runtime configuration,
hardware-profile environment, bootc and revision labels are checked against the
source. Both outputs must pass the package inventory, Toshy, desktop extension,
hardware/initramfs and bootc lint checks before publication.

The Actions summary records:

- The shared source image ID.
- Native rechunk/export/import elapsed time.
- Chunkah tool pull/rechunk/import elapsed time.
- Layer counts and local uncompressed image sizes.
- Published compressed size, immutable digest, and publication/alias elapsed time.

These are complete CI-path timings, not isolated packing-algorithm benchmarks.
The native path runs first, so filesystem caches may favor Chunkah. The Chunkah
time includes pulling its tool image. Retain the Actions run link and compare
the individual stages; the comparison run intentionally does extra work and
will not itself represent the total build time after adopting one rechunker.

All published builds now compress once with zstd:chunked, then assign other
tags using `skopeo copy --preserve-digests` from that immutable manifest. Each
tag is checked against the original manifest before its digest is signed.
This publication improvement applies independently of the chosen rechunker.

After a successful published MacBook9 comparison build, switch when ready:

```sh
sudo bootc switch ghcr.io/networkoctopus/silverletter-macbook9:testing-chunkah
sudo systemctl reboot
```

For the MacBook Air, use `ghcr.io/networkoctopus/silverletter:testing-chunkah`.
The first switch changes the layer layout and may need most or all layers.
Check audio/suspend, keyboard/trackpad, Wi-Fi/Bluetooth, camera and Setup on
the intended hardware; retain the previous deployment for rollback. Record a
later changed-content update using `docs/bootc-update-comparison.md`, followed
by reboot and an explicit rollback check, before adopting Chunkah for `testing`.

To return to normal testing, switch to the same image name with tag `testing`
and reboot. Bootc's client storage configuration is a separate concern:
choosing Chunkah does not itself enable partial downloads within changed layers.
