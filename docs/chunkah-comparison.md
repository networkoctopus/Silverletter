# Compare rechunkers on GitHub

Use the existing **Build container image** workflow on branch **`testing`**.
Choose your variant and one of these tags:

| Tag | What runs | Published result when publish is enabled |
| --- | --- | --- |
| `testing` | OS build, Chunkah, validation | Normal testing image |
| `testing-chunkah` | One OS build, both rechunkers, validation of both results | Chunkah comparison image only |

Keep **publish** off for a validation-only run, or enable it to produce the
comparison image for deployment. No local build or recompression is required.
The comparison does not overwrite `testing` or `latest`. Both normal tags now
use Chunkah alone with the same 256-layer limit.

Both rechunkers use the same locally built image and target **256 total OCI
layers**. Chunkah uses `--max-layers 256`. The native tool uses
`--max-layers=255` because OSTree adds one metadata layer. The native comparison starts from the source image because the
published Chunkah tags do not carry a native packing plan.

## MacBook9 results

| GitHub run | Native layers | Native step | Chunkah layers | Chunkah step | Published layer payload |
| --- | ---: | ---: | ---: | ---: | ---: |
| [358](https://github.com/networkoctopus/Silverletter/actions/runs/50020341262) | 65 | 623 s | 256 | 113 s | 2607.8 MiB |
| [359](https://github.com/networkoctopus/Silverletter/actions/runs/50054420413) | 256 | 811 s | 256 | 202 s | 2607.8 MiB |

Times include GitHub step overhead. Both runs used the same base digest,
1,742 RPMs and 154,918 scanned files. The published Chunkah manifests shared
246 layer digests. The second compressed payload was 1,527 bytes smaller.
The local Podman size measures uncompressed layers, including archive
overhead. The original summaries measured only repacked outputs. Future runs
also record the source image size before either tool runs.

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

- The source image ID, layer count and local uncompressed size.
- Native rechunk/export/import elapsed time in comparison runs.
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
by reboot and an explicit rollback check before promotion to main.

To return to normal testing, switch to the same image name with tag `testing`
and reboot. Bootc's client storage configuration is a separate concern:
choosing Chunkah does not itself enable partial downloads within changed layers.
