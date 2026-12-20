# A Sports App

![The native Following screen showing the Red Sox at Fenway](docs/following.png)

A Qt Quick and C++20 sports dashboard with an offline preview and a working
local audio player. The same player follows you from Radio to Following and
the compact window. All games and stations are still fixtures. The app
makes no network requests and needs neither Yakker nor Sportray installed.

[Integration roadmap](ROADMAP.md) · [Hockey](docs/hockey.png) · [Boston radio](docs/radio.png) · [Compact player](docs/compact.png) · [Local audio](docs/sample.png)

## Try it

```sh
bin/build
./build/a-sports-app --mode sample
```

Press **Play** to hear *Ballpark*, an original 64-second instrumental loop.
Drag the waveform or skip 30 seconds. Try **Ctrl+1** to follow the Red Sox
and **Ctrl+E** to shrink the window while listening. Pause keeps your place.
Stop returns to the beginning. The [Go helper](audio/README.md) decodes
the MP3 and reports the waveform and playhead. If the helper or device fails,
the player shows an error and offers Retry.

Selecting WEEI or another station saves a preference while the local loop
continues. Sample mode also remembers the featured game, station favorites,
volume, contrast and motion in `profile.json` under Qt's app configuration
directory. Only one sample window can own the profile. Captures, diagnostics
and demo sessions leave it alone.

Run `./build/a-sports-app` or pass `--mode demo` for the original visual
preview. Playback, Go live, Record and Clip are simulated in memory in this
mode. Close it to reset the demo.

## Build

Use a C++20 compiler, CMake 3.21 or newer, Qt 6 with Quick, Quick Controls,
SVG, WebP image support and Qt Test, plus Go 1.23 or newer with a C compiler
for cgo. The first build may download Go modules. On Windows use the MSVC
Qt kit and MinGW-w64 GCC for cgo. Develop on current Qt. Linux checks cover
Qt 6.12.1 and 6.8.3. CMake still accepts 6.5, which hasn't been verified.
Native Windows and macOS checks are pending.

For a direct build with Qt on the CMake prefix path, run

```sh
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --config Release --parallel 4
ctest --test-dir build -C Release --output-on-failure
```

The helper belongs beside the executable, including inside the macOS app.
For a Qt-only demo without Go, use a separate build directory.

```sh
cmake -S . -B build/demo -DCMAKE_BUILD_TYPE=Release -DSPORTS_BUILD_AUDIO=OFF
cmake --build build/demo --config Release --parallel 4
```

## Explore

| Shortcut | Action |
| --- | --- |
| Ctrl+1 | Feature the Red Sox at Fenway Park |
| Ctrl+2 | Feature the Bruins in the hockey arena |
| Ctrl+3 | Open Radio with the Boston skyline |
| Ctrl+E | Toggle between the full window and compact player |
| Space | Pause or resume playback |
| Escape | Dismiss an overlay, expand the player or return to Following |

The upper-left button opens the scene chooser. The circular arrow switches
sample slates. Select a live score to feature it, or a scheduled matchup to
preview the venue and time. Hide a score to mask it across views.

In Radio, switch between Favorites and All stations, search, or click a
heart. The sliders button opens high-contrast and motion settings.

The compact player requests 480 × 320. Drag the scene to move it and the
bottom-right corner to resize it. A tiling compositor can override the
requested window size. Use a floating window to see the intended dimensions.

## Test playback and rendering

Run `bin/test` to build and run the offscreen suites. They cover both player
modes, navigation and controls, the Go engine, profile integrity, protocol
errors and helper recovery. Automated playback uses a silent output device.
To check the native audio device with volume set to zero, run

```sh
./build/a-sports-app --mode sample --audio-smoke-test
```

Use the capture options to render a specific scene.

```sh
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software ./build/a-sports-app --view radio --size 1400x1120 --capture /tmp/radio.png
```

Available views are `following`, `hockey`, `radio`, `compact`, `scores`,
`standings` and `library`. The screenshots above were captured from Qt.
Each scene uses a single still image with a horizon-aware crop, a softened
copy sampled under each glass panel and a separate layer of native controls.
All four stations share the Boston radio background in this study.
See [artwork notes](assets/README.md) for sources and scope.

## Check an installed build

With a deployable Qt SDK, build and install into a fresh directory. The
[desktop workflow](.github/workflows/desktop.yml) includes the native steps
for each OS, including ad hoc signing on macOS.

```sh
cmake -S . -B build/package -DCMAKE_BUILD_TYPE=Release -DSPORTS_DEPLOY_QT=ON
cmake --build build/package --config Release --parallel 4
cmake --install build/package --config Release --prefix "$PWD/build/stage"
python3 bin/check-package "$PWD/build/stage"
```

The check clears SDK search paths, starts the installed app from a temporary
directory, captures three views and tests local playback on silent output.
