# Phase 9C · Linux performance and reliability

Closing the window to the tray during playback reduced median Qt process CPU from **2.05% to 0.53% of one core** in the local radio test. Playback and the rewind buffer kept advancing on the same connection. Showing the window restored the current waveform. Radio used less CPU with the window open too. Compact playback and pause were effectively unchanged.

## Radio session

The [opt-in measurement](../tests/live_audio.cpp) uses the production Qt Quick views and audio helper, an isolated profile and library, a fake desktop service and a local MP3 served over loopback. It seeds about 40 seconds of history before pacing the stream. Output is silent and score polling is disabled. Each phase settles for 400 ms and then runs the event loop for five seconds. The fixture verifies that only one stream opened, the hidden player advanced and the paused cursor held.

Linux x86-64, Qt 6.12.1 Release, software rendering offscreen. Each cell is the median of three runs. The Qt test process includes the local stream server. The separate Go helper is measured below. RSS is resident memory at the end of each phase, including mapped resources. Small differences can vary with cache state and other activity.

| Phase | CPU before | CPU after | RSS before | RSS after |
| --- | ---: | ---: | ---: | ---: |
| Idle, Radio | 0.01% | 0.01% | 128.5 MiB | 120.3 MiB |
| Radio, 1120 × 896 | 5.25% | 4.55% | 129.4 MiB | 121.1 MiB |
| Hidden, still playing | 2.05% | 0.53% | 130.1 MiB | 121.5 MiB |
| Compact, 480 × 320 | 2.30% | 2.31% | 129.5 MiB | 121.4 MiB |
| Paused, still buffering | 2.22% | 2.20% | 129.5 MiB | 121.4 MiB |
| Stopped | 0.01% | 0.01% | 129.5 MiB | 121.4 MiB |

The baseline used the pre-optimization Qt player and the helper from `ec9ad9d`. The candidate includes the 9C helper fixes and the Qt changes in `5899c6c`. The steady playback samples went from 50 full state notifications in five seconds to zero. The timeline still updates. Both versions swapped 51 frames in Radio and zero while hidden. The test process returned to its starting descriptor count after Stop. The standard tests separately check desktop seek, volume, pause, resume and waveform restoration.

## Startup, artwork and recording

- Seven Radio launches after one warm-up per build gave median first frames of 178 ms before and 175 ms after. These were build-tree demo launches with separate writable QML caches using the [first-frame timer](../bin/benchmark-artwork). Alternating builds with the default cache measured 177 and 190 ms. Treat startup as sensitive to cache conditions.
- Twenty passes through all 28 Soft dusk scenes completed 560 switches. With motion disabled, the median of the last 19 passes’ per-pass display times was 21 ms at p50 and 36 ms at p95. Median RSS was 167.6 MiB over the first five passes and 163.3 MiB over the last five. Following, hockey, Radio and compact demo PNGs were byte-identical to the 9A build.
- Three minutes of simultaneous playback and recording from separate local streams produced 179.236 seconds of playable audio in each build. Both recordings finished automatically, passed Opus page checks and reopened through EOF. Helper peak RSS was 19.4 MiB before and 19.1 MiB after. CPU time was 7.64 and 7.82 seconds. The largest interval between live progress reports was 103 and 102 ms respectively. The silent test cannot establish audible continuity.
- The suite also covers disconnected streams, recovery after a recorder exit, adjacent schedules, real overlaps, failed captures, duplicate date requests, manual refresh, stale results and offline retry. All 18 Linux test groups passed.

## Repeat locally

After a Release build with tests and audio enabled, run from the repository root. The performance row is opt-in. Keep timing comparisons on the same machine and renderer. The regular test suite has no CPU or memory thresholds.

```sh
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software
for run in 1 2 3; do
  SPORTS_TEST_HELPER="$PWD/build/a-sports-audio" SPORTS_BENCHMARK_MS=5000 \
    build/live_audio_tests liveSession:runtime
done
SPORTS_SCENE_CYCLES=20 SPORTS_SCENE_ALL=1 SPORTS_SCENE_NO_MOTION=1 \
  build/live_score_tests sceneSoak
bin/soak-dvr --helper "$PWD/build/a-sports-audio" --seconds 180
```

For a deployed Qt package use the [packaged startup benchmark](../README.md#check-an-installed-build) with the matching Qt libraries. Real broadcasts, physical outputs, sleep and resume, native GPU rendering over a full game and Windows and macOS sessions remain field checks.
