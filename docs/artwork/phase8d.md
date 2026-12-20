# Phase 8D · Offline artwork and packaged performance

**Keep the art in the app.** The selected Linux package shrank from 176.0 to 113.3 MiB compressed. It retains all 28 backgrounds, all station marks and all team artwork. Radio and Library can display any of the 19 cities on the first visit offline.

The [Qt comparison sheet](phase8d-comparison.png) shows unscaled crops of the Chicago radio view and United Center scoreboard, plus the full 480 × 320 Dublin window. The columns show the PNG baseline, selected JPEG build and WebP alternative. Scores come from test fixtures.

## What ships

- The [build rules](../../cmake/Artwork.cmake) give each image one stable resource ID. Qt reads the format from the data. The [native encoder](../../tools/pack-artwork.cpp) writes only to the build tree. A normal incremental build reuses unchanged output.
- **Scenes** · Keep the three demo photos as their original PNGs. Encode the other 25 at original dimensions as quality 94 JPEG. Total scene storage fell from 69.2 to 27.4 MiB. The four original demo captures still match pixel for pixel.
- **Teams** · The 954 raster marks fell from 53.4 to 29.3 MiB. Use lossless WebP only when it is smaller and a decode reproduces every premultiplied pixel, including antialiased edges. Otherwise keep the original PNG. The SVG marks and station images stay unchanged.
- **Loading** · [SceneBackdrop](../../ui/SceneBackdrop.qml) loads the requested local photo on demand. The visible and incoming layers share a bounded [glass sample cache](../../src/backend.cpp). The settings panel no longer loads hidden scene thumbnails.

The 25 converted scenes occupy 20.3 MiB. That is the most a remote service could remove from the installed files while keeping the demo scenes local, before downloader and cache costs. A full local cache would use that space again. Keep the 37 bundled stations available offline. Revisit optional downloadable artwork packs if the venue collection grows substantially.

## Linux package comparison

December 20, 2026 · Linux x86-64 · Release · Qt 6.12.1 SDK with Qt Quick software rendering offscreen. Each installation includes Qt, QML, plugins, the Go audio helper and notices. Sizes are in MiB. The baseline uses PNGs for all scenes and raster team marks. Both alternatives use the same optimized logos and preserve the three demo PNGs.

| Build | App executable | Installed files | tar.gz | Radio first frame | Scene ready p50 / p95 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original PNG | 124.5 | 270.6 | 176.0 | 171 ms | 28 / 34 ms |
| **JPEG 94** | **58.8** | **204.8** | **113.3** | **175 ms** | **17 / 31 ms** |
| WebP 94 | 51.2 | 197.3 | 105.8 | 168 ms | 28.5 / 32 ms |

JPEG saved 62.7 MiB (35.6%) in the archive and 65.8 MiB installed. WebP saved another 7.5 MiB, but took longer to load and softened fine color detail. In the Qt 6.12.1 build, JPEG used 4:4:4 sampling. Mean per-image RGB PSNR against the 25 source PNGs was 40.36 dB for JPEG and 33.95 dB for WebP. Higher means closer to the source. ImageMagick 7.1.2 measured the encoded files with `magick compare -metric PSNR`. The visual review also checked Seattle, thin cables, bright windows, crest edges and the glass panels.

Qt 6.8.3 produced 4:2:0 JPEGs with the same quality setting. Its PNG, JPEG and WebP archives were 170.0, 101.6 and 99.8 MiB respectively. Use the target kit for comparisons. Quality numbers and package sizes can differ between Qt versions.

### Method and checks

- Installed size sums regular files with no symlink double counting. Archives use tar and gzip level 6. The [Linux benchmark](../../bin/benchmark-artwork) starts the installed demo from an empty working directory. First frame is the median of seven fresh processes after one warm-up, from launch to Qt’s first rendered Radio frame. The similar timings give no clear startup advantage.
- [Scene cycling](../../tests/live_scores.cpp) uses the matching test executable with the installed Qt libraries and plugins, an isolated profile and no network or real audio. It changes stations for the 19 cities, then selects the other nine photos directly. Each switch checks image readiness, displayed ID and glass samples. The table uses the median of each pass’s p50 and p95 over six passes after one warm-up, motion disabled. These are QML timings. They exclude physical display latency.
- With motion enabled, seven passes completed 196 transitions. After the first pass, the median transition began displaying the requested layer in 35 ms and settled in 451 ms with the 420 ms fade.
- An accelerated run completed 100 passes (2,800 switches) in 61 seconds. Median resident memory sampled after passes 10–20 and 90–100 was 168.9 MiB in both windows. A prior 160-pass process received SIGTERM after 125 passes and is excluded. The completed run checks rapid cache turnover. A multi-hour native GPU session remains open.
- All six packages passed [installed checks](../../bin/check-package) including real image decoding, sample playback, isolated import and local recording. A test copy missing the JPEG plugin failed on the first JPEG scene. Both Qt versions passed all 18 Linux test groups. The Qt-only build passed 9 groups, and the 150% scene checks passed. Native Windows, macOS and physical graphics checks remain open.

## Repeat the comparison

Use the [package build instructions](../../README.md#check-an-installed-build) with a clean deployable Qt SDK and separate build and stage paths for each configuration. The host distribution’s Qt picked up a third-party input plugin that could not be relocated, so the measured packages use the same standalone kits as CI.

| Variant | CMake options |
| --- | --- |
| Original PNG | `-DSPORTS_SCENE_FORMAT=png -DSPORTS_PACK_LOGOS=OFF` |
| JPEG (default) | `-DSPORTS_SCENE_FORMAT=jpeg -DSPORTS_PACK_LOGOS=ON` |
| WebP | `-DSPORTS_SCENE_FORMAT=webp -DSPORTS_PACK_LOGOS=ON` |

For a Linux build in `build/package` installed to `build/stage`, run

```sh
python3 bin/check-package build/stage
bin/benchmark-artwork build/stage --tests build/package/live_score_tests
bin/benchmark-artwork build/stage --tests build/package/live_score_tests --runs 0 --motion
bin/benchmark-artwork build/stage --tests build/package/live_score_tests --runs 0 --cycles 100
tar -C build/stage -cf - . | gzip -6n >build/stage.tar.gz
```

The driver requires Qt Test from the same deployed kit. To run just the installed startup check, omit `--tests`. For a toolchain that cannot run a native encoder during the build, use the original PNG configuration.
