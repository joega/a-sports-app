# A Sports App

![The native Following screen showing the Red Sox at Fenway](docs/following.png)

A Qt Quick and C++20 visual study of a sports dashboard and desktop radio.
All games, standings, playback, clips and recordings are simulated in memory.
The app makes no network requests, plays no sound, writes no recordings and
does not connect to Yakker or Sportray.

[Integration roadmap](ROADMAP.md) · From the current preview to live scores, radio and recording.

[Hockey](docs/hockey.png) · [Boston radio](docs/radio.png) · [Compact player](docs/compact.png)

## Run

Use Qt 6.5 or newer with Quick, Quick Controls, SVG, WebP image support,
CMake 3.21 or newer and a C++20 compiler. The default test build also uses Qt Test.
The local preview was built and tested on Linux with Qt 6.12.1. Windows and
macOS builds have not been verified.

```sh
bin/build
./build/a-sports-app
```

Or configure directly using CMake with Qt on the prefix path.

```sh
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --config Release
```

## Explore

| Shortcut | Action |
| --- | --- |
| Ctrl+1 | Feature the Red Sox at Fenway Park |
| Ctrl+2 | Feature the Bruins in the hockey arena |
| Ctrl+3 | Open Radio with the Boston skyline |
| Ctrl+E | Toggle between the full window and compact player |
| Space | Pause or resume simulated playback |
| Escape | Dismiss an overlay, expand the player or return to Following |

The upper-left button opens the scene chooser. The circular arrow switches
sample slates. Select a live score to feature it, or a scheduled matchup to
preview the venue and time. Hide a score to mask it across views.

In Radio, switch between Favorites and All stations, search, or click a
heart. Drag along the waveform, try the 30-second controls and click the
delay to go live. The player stays on the same station as you browse.
Record and Clip add illustrative entries to the session library.
The sliders button opens high-contrast and motion settings.

The compact player requests 480 × 320. Drag the scene to move it and the
bottom-right corner to resize it. A tiling compositor can override the
requested window size. Use a floating window to see the intended dimensions.

## Check the rendering

Run `bin/test` for offscreen Qt tests. They exercise the real controls,
preservation of player state and navigation at multiple sizes, and fail
on QML engine warnings. Use the capture options to render a specific scene.

```sh
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software ./build/a-sports-app --view radio --size 1400x1120 --capture /tmp/radio.png
```

Available views are `following`, `hockey`, `radio`, `compact`, `scores`,
`standings` and `library`. The screenshots above were captured from Qt.
Each scene uses a single still image with a horizon-aware crop, a softened
copy sampled under each glass panel and a separate layer of native controls.
All four stations share the Boston radio background in this study.
See [artwork notes](assets/README.md) for sources and scope.
