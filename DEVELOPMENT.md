# Building and testing A Sports App

[Quick start](README.md#try-it) · [User guide](USER_GUIDE.md) · [Source layout](#where-to-make-changes)

- [Build requirements and CMake commands](#build)
- [Playback, rendering and desktop tests](#test-playback-and-rendering)
- [Linux installation and rollback](#install-a-linux-build-for-your-account)
- [Signed desktop updates](#signed-desktop-updates)
- [Package checks and upgrade tests](#check-an-installed-build)
- [Linux test archive](#make-a-linux-test-archive)

## Build

Use a C++20 compiler, CMake 3.21 or newer and Qt 6 with Quick, Quick
Controls, Widgets, Network, SVG, JPEG, WebP and a working TLS backend. Tests use Qt Test,
Qt Quick Test and Python 3 for DVR and provider integration checks.
The helper uses Go 1.24 or newer and a C compiler for cgo. Use Make on
Linux and macOS. On Windows use the MSVC Qt kit, MinGW-w64 GCC for cgo
and Ninja for Opus.

The first audio build downloads Go modules and checksum-pinned Opus
1.5.2 and libopusenc 0.2.1 archives. For an offline build with cached Go modules, pass
`-DSPORTS_OPUS_ARCHIVE=/path/to/opus-1.5.2.tar.gz` and
`-DSPORTS_OPUSENC_ARCHIVE=/path/to/libopusenc-0.2.1.tar.gz` to CMake.
Both libraries are linked statically. Develop on current Qt. Linux checks cover Qt 6.12.1
and 6.8.3. CMake still accepts 6.5, which hasn't been verified. Native
Windows and macOS checks are pending.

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

### Build identity

Run `a-sports-app --version` to identify a build. A Release compiler
configuration still produces a development snapshot by default. The
display includes the first twelve characters of Git HEAD. Local edits
are not reflected in that identifier. For an exported tree, supply the
full Git object ID with `-DSPORTS_SOURCE_REVISION=<commit>` or expect
`revision unknown`. Use a clean checkout when qualifying a candidate.

To label a release, explicitly pass `-DSPORTS_RELEASE_VERSION=0.2.0`
with the exact numeric project version and a known revision. This does
not enable signing or publish anything. Each packaged build carries its
identity and [release notes](CHANGELOG.md) alongside the app resources.

## Test playback and rendering

Run `bin/test` to build and run the offscreen suites. Local HTTP servers
need loopback access. The default suite uses score fixtures and silent
playback, with no requests to public feeds. To test the native device
at zero volume with the local MP3, run

```sh
./build/a-sports-app --mode sample --audio-smoke-test
```

### Linux desktop checks

To check window placement on Linux, run
`python3 -B tests/hyprland_windowing.py build/a-sports-app`.
The test runs Hyprland inside a private virtual KWin display with a
temporary profile, isolated session buses and silent audio. It needs
`kwin_wayland`, Hyprland with Lua dispatchers, `hyprctl`, `dbus-daemon`
and `wtype`. Set `KWIN_PREFIX` for a staged KWin installation.

For input timing on Linux, build the Release `sports_tests` target with
Ninja. With the matching Qt development libraries on the pkg-config path,
run `python3 tests/benchmark_interactions.py build` from the checkout.
The benchmark reuses that build’s embedded QML. It reports median, 95th
percentile and maximum milliseconds from a click to the first offscreen
software frame for tab changes, replay steps and switching player size.
The frame interval during rapid seeks includes input dispatch. These demo
measurements include artwork reads and exclude display latency, audio
decoding and station startup.

Add `--live-switches` to exercise the same 52 player round trips directly
in Radio with live bindings. This mode uses an empty temporary profile,
disables score polling and leaves the audio helper stopped. It skips the
demo tab and seek loops. Use headers matching the target build.

For player switches the incoming player must be visible, the backdrop
must fit the target size and the Play control must be within the window
at scene graph synchronization. The window must have the requested size
at both synchronization and swap. Play may be disabled in the silent
fixture. The restore metrics measure that first matching frame.
`restore_complete` and `restore_short_complete` also require the search
box and the same visible station row IDs as the initial Radio view.
Both timings start at the click. The driver waits for the directory
before reversing again. The checks cover layout and row presence.
Image decoding completion and physical presentation are outside their
scope. Use this same driver for both builds when comparing earlier
revisions, since older drivers could count a frame with stale geometry.

Add `--profile` to trace each switch in milliseconds from click start.
`input_ms` marks the start of mouse release handling and `release_at_ms`
marks its return. Their difference includes synchronous QML work.
`item_at_ms` marks when the selected loader publishes its item, including
reuse. It does not isolate construction cost. `sync_at_ms` and `swap_at_ms`
bound the synchronization and rendering interval for the player.
The Qt signals at `render_at_ms` and `rendered_at_ms` bracket rendering
within that interval. The basic render loop runs on the GUI thread.
`thread_ms` and `process_ms` measure CPU consumed between the click and
the first usable swap by that thread and the entire GUI process respectively.
On Linux, `start_mono_ms` uses CLOCK_MONOTONIC to align concurrent traces
on the same machine. Add `complete_at_ms` for the end of the interval.
`thread_to_sync_ms` is the GUI thread CPU time up to the matching frame's
synchronization signal. Subtract it from `thread_ms` to estimate CPU
during synchronization and drawing. A missing signal gives -1.
The Linux driver also reports GUI thread counters from click preparation
through the first usable swap. `minor_faults` and `major_faults` count
page faults without and with I/O. `voluntary` and `involuntary` count
context switches. These totals help investigate a slow frame alongside
thread CPU time. They cannot identify a specific blocking call.
Both CPU clocks exclude the audio helper and compositor. Concurrent work can make
process CPU time exceed elapsed time.
`complete_at_ms` records the first swap with the populated directory
on restore and matches the player swap on entry. `size_swap_at_ms`
records the first swap at the target size and mode even if the player
was not ready. `resize_at_ms` and `resize_done_ms` bracket delivery
of the first matching Qt resize event. They can follow the swap.
Only compare the end of resize with item creation when they occur in
that order. These markers measure Qt dispatch and cannot isolate time
in the compositor. A missing event is recorded as -1. Iterations -1 and
0 are warmups, positive numbers are timed visits and -2 marks the separate
32-second visit.

The Linux driver samples process RSS at startup and after 52 player
round trips. The demo also samples after four tab warmups and 40 switches.
Compare runs on the same host, since RSS includes shared pages and memory
the allocator can reuse.

For actual playback, use an integrated build with its matching audio
helper beside the executable. These Linux probes serve the bundled MP3
at its normal bitrate on loopback and decode through a silent output.

```sh
python3 -B tests/benchmark_interactions.py build --headless-wayland --profile --playback live-only
python3 -B tests/benchmark_interactions.py build --headless-wayland --profile --playback rewind
```

For controlled CPU contention on Linux, use `--cpu-pair GUI WORKER`.
Pick two allowed logical CPUs that share a physical core, for example
2 and 3 **only if** `lscpu -e=CPU,CORE,SOCKET` shows the same core and
socket. The probe checks sibling topology and requires `taskset`. It
pins the GUI and its child decoder to the first CPU and runs one busy
worker on the second. The loopback server and compositor remain unpinned.
Use short playback runs with at most 60 seconds of score replay. The
worker stops when the test exits and has an independent timeout.

Add `--share-gui-cpu` to put a second bounded worker on the GUI's
logical CPU as well. This introduces scheduling contention in addition
to the load on its sibling. Compare both builds under the same worker
configuration. Check `involuntary` and the gap between `thread_ms` and
`swap_at_ms` before attributing a slower swap to the UI.

```sh
python3 -B tests/benchmark_interactions.py build --headless-wayland --profile --playback rewind --score-seconds 20 --multi-league --cpu-pair 2 3
```

Compare identical builds of the driver across revisions. Reverse the
order of the two builds in the second run. Keep the delay between clicks
consistent. The 20-second example waits 209 ms in each layout. It tests
quick reversals with the station rows still available. Repeat with
`--score-seconds 30 --score-trips 3` to spend 2.5 seconds in each layout.
This crosses the one-second row expiry and the two-second Linux memory
reclaim. Pool several runs before interpreting the slower frames.

On the default Radio view only the idle search and filter controls and
empty list survive a longer compact visit. Searches and filtered views
unload completely. Opening the compact station picker also releases the
desktop directory. The compact toolbar is built on its first visit and
detached from the window on restore. Radio and compact share the five transport buttons during a switch.
Both player surfaces still unload on exit. Leaving Radio without an
active session or recording also releases the buttons.

The probe checks both layouts, the expected presence of the seek track,
the same station and session, a single HTTP request and successful Stop.
The rewind cursor must advance. Live only exposes no seekable duration.
Timings measure the Qt frame swap. Use a listening trial for audible gaps.

Add `--score-seconds 180` to either playback command to spread the 48
timed round trips over at least three minutes. Choose 20–43200 seconds.
The driver changes a local NHL response every second and passes it through
the provider parser, scoreboard cache and live catalog. Public polling
stays disabled. This deliberately stresses updates more often than normal.
Each return must show the live broadcast. The last check visits Scores
and waits for another score change with the player still present.

For a three-hour session with simultaneous updates, run this on an integrated
Linux build. Repeat with `--playback live-only` to exercise the other mode.

```sh
python3 -B tests/benchmark_interactions.py build --headless-wayland --profile --playback rewind --score-seconds 10800 --multi-league
```

To isolate returns after a long compact visit, add `--score-trips 1`
and use `--score-seconds 450`. This gives one timed visit per size and
112.5 seconds per layout, the same dwell as the three-hour run. Four
immediate-reversal warmups remain separate. A single visit is useful
for a trace. Use repeated runs for a latency distribution.

Each second the driver replays NHL, NBA, NFL and Premier League fixtures
in one burst and checks every selected game after the last publication. This
tests local provider processing with a paced MP3 and silent output. No
public scores or live broadcasts are fetched. Replace `--multi-league`
with `--all-leagues` to include MLB, MLS, college football and men's
college basketball. Use `--score-seconds 21600` for six hours. Keep the
original four-league option for comparisons with previous runs. The minute progress lines
count bursts, include both layout counts and sample GUI memory. The
`playback_passed` marker requires the final Scores check, successful Stop
and a single station request when using the score workload.

With `--profile`, each `score_trace` records elapsed and GUI thread time
for parsing, publishing and checking the entire batch. It includes synchronous
bindings and excludes later paints. Match `start_mono_ms` to `player_trace`
to check for overlap. The player's cumulative GUI CPU milestones share the same
origin. `thread_to_input_ms` marks release handling, `thread_to_unload_ms`
marks the page loader publishing a null item, `thread_to_resize_ms` marks
the requested resize, and `thread_to_item_ms` marks the new page. Compare
with `thread_to_sync_ms` to see work before synchronization. The elapsed
counterpart of the null item signal is `unloaded_at_ms`. Deferred object
destruction can happen later. A missing milestone is reported as −1.

On Linux, `queue_ms` samples the GUI thread's run queue delay from
`/proc/thread-self/schedstat` across the click and first usable swap.
It excludes time asleep waiting for other threads or I/O. Unavailable
counters report −1 and kernels with accounting disabled may report zero.

The probe rejects stalled updates, a missing layout, changes in transport,
and a rewind cursor more than two seconds from the paced stream, allowing
for rollover. In Live only, max_drift_ms is unused because there is no
timeline. Compare RSS samples within the same layout. The printed gaps
measure score delivery on the Qt event loop, not audible gaps at a speaker.

Use `--memory-stress` for 250 round trips at 480 × 320. Add
`--live-switches` to exercise the isolated live station directory. At trips
1, 10, 52, 100 and 250 compare window object counts and resident memory
after 500 ms in each layout. The probe checks that every outgoing page and
player dies and that the session survives. A final compact sample at three
seconds includes idle reclamation. On Linux with glibc, staying compact
for two seconds lets the QML engine collect unused script objects before
the allocator returns free pages to the OS. A held mouse button or open
overlay skips this one-shot cleanup. Close overlays and release the
pointer before testing memory. Rapid reversals restart the timer.
Use the same allocator and renderer when comparing measurements.

On Linux with readable `/proc/self/smaps_rollup`, the settled stress and
32-second expiry checkpoints also print `settled_memory`. Compare
`anonymous_kib` across fresh processes in alternating order. It includes
allocator arenas and other anonymous pages while excluding ordinary
file-backed code and artwork. The object count includes hidden controls.
For RSS comparisons, stage both executables the same way, for example
by copying each build to its own fresh directory. A freshly linked
binary and a copied binary can have different amounts of their embedded
artwork mapped into resident pages. Check `/proc/<pid>/smaps` for the
executable mapping if RSS and anonymous memory move in opposite directions.
With glibc 2.33 or newer, `allocator_memory` also reports allocated
and free arena space and separately mapped space via `mallinfo2`.
Free arena space can include pages already returned to the OS. These
values do not add up to RSS or establish whether an object leaked.

The player builds one layout at a time. Three separate probes enter the
480 × 320 window, sample RSS and the former player's lifetime at one second,
then check the same session on return after 32 seconds.

- `--first-restore` measures the first visit in the demo.
- `--settled` adds the visit after 52 demo round trips.
- `--live-restore` opens Radio directly with live bindings, a disposable
  profile, no score polling and no running audio helper. Use a build that
  matches the current headers. This checks UI cost without playing a stream.

Report these individual visits separately from rapid-toggle medians. For paired runs,
use identical Qt builds and fixtures, then reverse the order and report
both results. Use `--headless-wayland` for a separate private Sway check.

For the live UI with local scores, run
`SPORTS_MEASURE_TABS=1 QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software build/live_score_tests repeatedSportsTabs scoreboardBusyDay`.
The live tab timer ends after input and layout. The busy-day case checks
highlight and keyboard behavior across six jumps on a 121-game board.
These timings are separate from the demo’s frame swaps.

Add `--headless-wayland` to exercise the compositor in a disposable Sway
session. Use `--wayland` on an active Linux desktop to show the silent
demo on the current display. The window must float for the resize checks.
The driver switches between Radio and each compact size, verifies the same
session and checks the geometry again after Wayland configure events settle.
Two warmups per size reverse immediately after the first compact frame to
catch delayed resizes. The driver checks both the restored window and the
saved player size. The 100 ms settling time is outside each measured interval.
The Wayland runs report seek intervals longer than 1.5 refresh periods.
This measures Qt frame swaps under sustained input. It cannot determine when
pixels reached the monitor or how many frames the display dropped.

For a silent Linux run with actual decoding, set `SPORTS_TEST_HELPER` to
the absolute path of the matching audio helper. Run
`SPORTS_BENCHMARK_MS=12000 QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software build/live_audio_tests liveSession:runtime`.
The loopback stream stays connected across hiding, eight player round trips,
a resize, pause and stop. Compare Qt process CPU, resident memory, file
descriptors, frame swaps and timeline notifications by phase. `lateFrames`
counts swaps in the second half of each interval to separate sustained
activity from startup effects. The probe watches window exposure like the
desktop app. While hidden, the helper still advances the timeline but defers
waveform scans until the next command. The probe checks for zero hidden
swaps and peak notifications. Use the desktop probe to include helper costs.

For desktop measurements, run
`python3 tools/benchmark_desktop.py --sports /path/to/a-sports-app` with
the extracted Wayland executable. The script uses Sway, `dbus-python` and
`dbus-daemon` in a private session. Add `--yakker /path/to/yakker-gio`,
`--owner /path/to/yakker-gio` (windowless) or `--sportray /path/to/sportray-desktop`
to compare builds.

The benchmark measures startup, idle use and playback with the window
visible and on another workspace. It uses a local stream, silent output
and a temporary profile. Add `--cycles 12 --seconds 5` to repeat background
listening, restoring, pausing, resuming and stopping in one process. Compare
stopped RSS and `open_fds` between cycles. The check rejects stalled playback,
cursor drift while paused or stopped and unexpected reconnects.

The Linux probe also reads each thread's voluntary and involuntary context
switch counters at both ends of a sample. Rates include only threads seen
at both points. Check `unmatched_threads` for churn. These counters describe
scheduling activity and cannot measure wakeups or battery use directly.

Add `--settle-seconds 60` to a run with `--cycles` to sample again after
a minute idle. The wait is excluded from the sample. Check the `processes`
array for the app and audio helper separately. Compare the last `stopped`
and `settled` samples with the initial `idle` measurement. Linux builds
with glibc ask the allocator to return unused desktop pages after five
seconds without a playback session or active recording. Retuning restarts
the wait. The Go audio helper makes its own one-shot request after a
live Stop. For paired runs, use a cooldown longer than five seconds and
check that the same number of stream requests occurred. Retained resident memory
alone does not establish whether a resource leaked.

To measure startup separately, add `--startup-only --runs 10` to the
`--sports` command above. Exclude launch 0 when comparing warm medians.
The script records window mapping, the updater readiness acknowledgement,
the first stream request and the first advancing MPRIS position. Readiness
is polled every 250 ms. The position reflects helper and bus update intervals.
Neither measurement establishes when a listener hears sound.

To check recording and rewind together on Linux, use the same desktop
dependencies plus FFmpeg. Keep the executable beside its matching audio
helper. The test creates a temporary home, private session bus, local fixture
station and silent output. It runs one scheduled capture while the player
moves between workspaces, rewinds and returns to live audio.

```sh
python3 -B tests/endurance_desktop.py build/a-sports-app --minutes 1
python3 -B tests/endurance_desktop.py build/a-sports-app --minutes 6 --rewind-minutes 5
python3 -B tests/endurance_desktop.py build/a-sports-app
```

The first command checks setup and finalization. The second crosses a
five-minute rewind boundary. The default run takes about 33 minutes and
checks the full 30-minute buffer. Each run reports resource samples and
requires the recording to decode through the end.

To check everyday **Live only** playback, add `wtype` to the Linux desktop
dependencies. The keys go to a private headless Wayland session. Each cycle
spends 10 seconds in compact mode, 35 seconds on a different workspace and
15 seconds back in full Radio. Allow extra time for startup, resizing,
pause, resume, seek, Go live and shutdown. Use a stable copy of the app
and its matching helper if another build will run at the same time.

```sh
python3 -B tests/endurance_desktop.py build/a-sports-app --live-only --minutes 2
python3 -B tests/endurance_desktop.py build/a-sports-app --live-only --minutes 240
```

The desktop test checks one uninterrupted loopback station connection, no
disk rewind file, temporary seekability on pause and resource growth by
layout. The player and helper CPU figures are percentages of one logical
processor. For callback continuity and deliberate network interruptions
use the [paced AAC and accelerated sample checks](audio/README.md) as well.

To rehearse game recording, run
`python3 bin/soak-dvr --helper build/a-sports-audio --game`. The local test
pauses playback of a growing file, extends the deadline for overtime, drops
the stream, checks the reconnected part and confirms the final with three
seconds of padding. It then plays across the break. For a longer test of
independent playback and recording, replace `--game` with
`--seconds 900 --disconnect`. Both use a disposable library and silent output.

For a longer Linux check, run `python3 tests/scene_endurance.py build`.
The test listens to one local stream and records a second while cycling
through all 36 city scenes 32 times. It reports resident memory for Qt and the
audio helper, then exercises saved playback, bookmarks and clip export.
Use `--cycles` to change the number of passes.

To check native output routing on Linux without physical speakers, run
`python3 tests/output_linux.py build/a-sports-audio`. This opt-in test
requires PipeWire, pipewire-pulse, WirePlumber with its policy profile,
pactl and dbus-daemon. It uses a private audio server, two virtual outputs,
a loopback station and the local MP3. It checks the destination of the
actual playback stream, the paused cursor and recovery when a device
disappears between discovery and selection.

### Public feeds

Run `python3 bin/check-stations build/a-sports-audio` to check the bundled
directory, or append IDs such as `weei-fm wbz-fm` to check a subset. Build
the helper from the same checkout first. This opt-in check decodes audio
without opening a playback device or using a profile. It probes up to three
stations at a time, prints IDs and statuses only, and exits nonzero if any
probe fails. Success confirms audio at that moment. It cannot confirm the
program, local game rights or long-term reliability.

For an optional Linux check of WEEI and 98.5 through a muted
native device, use a temporary test profile with the following command.

```sh
SPORTS_CHECK_STATIONS=1 SPORTS_TEST_HELPER="$PWD/build/a-sports-audio" \
  QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_QPA_PLATFORMTHEME= \
  ./build/live_audio_tests publicStations
```

To check public scoreboards, standings, club radio listings and a Bruins schedule, run
`QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software ./build/scores/score_tests -input scores/checks`.
This uses the production request limits and may take several minutes.

### Game radio coverage

Run `node scores/tests/check-radio-coverage.mjs` for an offline table of
usual assignments and gaps by league. The team picker can also learn
college teams from scores, so its initial list covers only part of the field.
The check exercises each bundled Raptors listing against the station catalog
and verifies that moving tipoff invalidates the assignment. The coverage
counts say nothing about online carriage. See the [station sources](assets/stations/SOURCES.md#team-and-game-radio-references).

Run `python3 -B tools/radio_audit.py` with Node available for an offline
report of station artwork, team gaps, broken mappings and dated listings
that expire in the next 30 days. Use `--as-of YYYY-MM-DD` for a repeatable
UTC date. Pass `--checks FILE` to summarize saved output from
`bin/check-stations`. The audit makes no network requests. Broken mappings
or assets fail the check. The report groups missing feeds by affected
teams and first game, lists source refresh dates and prioritizes failed
checks by upcoming assignments and usual teams. Review the original
team or league listing before extending a date range.

### Screenshot capture

Set `SPORTS_TEST_CAPTURES` to an existing absolute directory and run
`build/live_score_tests desktopNavigation compactRadioSize gameRadioEvidence`
with `QT_QPA_PLATFORM=offscreen` and `QT_QUICK_BACKEND=software` to capture
the five tabs, team picker, compact layouts and radio choices with local
fixtures. Use separate directories for each scale. At 200% use a virtual
screen at least 960 physical pixels wide and tall so the preferred
480 × 480 window fits.

Build the `screenshot_diff` target and run
`build/screenshot_diff BEFORE AFTER OUTPUT` on two PNG trees. Use the same
Qt version, fonts and display scale and choose a new output directory
outside the input trees. Open `OUTPUT/index.html` locally for changed pixels
and `OUTPUT/report.json` for all image sizes and bounds. Unmatched, unreadable
or resized images return 2. With `--strict`, changed pixels return 1. Clocks,
playheads and feed timestamps can change between otherwise identical runs.

The game-night tests replay hockey and baseball in live mode with synthetic scores
and local MP3 streams. Set `SPORTS_GAME_CAPTURES` to an existing absolute
directory when running `bin/test -R '^live_audio$'` to save the pairing,
protected matchup, radio and compact views for each sport. The radio test
also captures both compact layouts, the minimum size and saved playback.

Use the capture options to render a specific scene. Demo captures freeze the
animated waveform. Live captures request scores and wait five seconds.

```sh
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software ./build/a-sports-app --view radio --size 1400x1120 --capture /tmp/radio.png
```

Available views are `following`, `hockey`, `radio`, `compact`, `scores`,
`standings` and `library`.
Each scene uses a single still image with a horizon-aware crop, a softened
copy sampled under each glass panel and a separate layer of native controls.
Radio and Library share 50 skyline scenes across all 121 bundled stations.
The same artwork covers matching game venues and custom stations.
For a custom station, include the region when a city name is ambiguous.
Examples include `London, UK`, `Columbus, OH`, `Cleveland, OH` and `Dublin, Ireland`.
Other markets keep the gradient. You can listen to a station from another
city without changing the featured game’s background.
A native build converts the PNG masters once with Qt. The resulting files
stay in the build directory. The app embeds only the selected versions,
loads scenes as needed and keeps all artwork available offline.
See [artwork notes](assets/README.md) for sources and packing details.

## Install a Linux build for your account

Use a trusted AppImage generated by this project and keep its
`.inventory.json` alongside it. The installer executes the AppImage to
extract it. The inventory checks for damage and does not establish authorship.
Close the app and back up your profile and recordings before upgrading.

```sh
python3 tools/install_linux.py --install /path/to/a-sports-app-0.1.0-linux-x86_64.AppImage
```

Open **A Sports App** from the desktop launcher or run
`~/.local/bin/a-sports-app`. The installer verifies the extracted files
under `~/.local/opt/a-sports-app` before switching versions. It leaves your
data and login recorder alone and refuses to overwrite a different launcher.
After installing a second build, use `python3 tools/install_linux.py --rollback`
with the app closed to switch back. The older build must understand your
current profile. Keep new recordings when restoring any older settings.

For unattended recording, [refresh the private helper](USER_GUIDE.md#unattended-recording)
while idle after upgrading or rolling back. Check the next recording time.

## Signed desktop updates

The default build has an empty `SPORTS_UPDATE_PUBLIC_KEY`. It does not poll
for updates. The first trusted build needs to reach users through an
independently verified installation. A key downloaded alongside a package
cannot establish that trust.

To test a reviewed host package offline, keep its `.inventory.json` beside
it and run the following from the repository root. The tests use temporary
keys and a private cache. They do not install the package or publish files.

```sh
cd audio
SPORTS_TEST_UPDATE_ARCHIVE=/absolute/path/to/a-sports-app-0.1.0-linux-x86_64.AppImage \
  go test -mod=readonly -count=1 ./cmd/sign-update ./internal/appupdate
```

For an authorized release, keep the Ed25519 seed on a protected offline
signing machine outside the repository. Generate a key pair once. Never
pass the private seed to CMake or CI. The signing tool requires new output
files. These example commands run from the `audio` directory.

```sh
go run ./cmd/sign-update -generate -private /secure/update.key -public /secure/update.pub
```

Configure every integrated build with
`-DSPORTS_UPDATE_PUBLIC_KEY=<base64 public key>` using the contents of the
public file. Build and review the final packages, including any required
platform signing, before signing the release manifest. Pass the archives
for a single stable version as arguments. Each needs its own adjacent
inventory from the packaging tools.

```sh
go run ./cmd/sign-update -private /secure/update.key -out /reviewed/update.json \
  /reviewed/a-sports-app-0.1.0-linux-x86_64.AppImage \
  /reviewed/a-sports-app-0.1.0-windows-x86_64.zip \
  /reviewed/a-sports-app-0.1.0-macos-arm64.zip \
  /reviewed/a-sports-app-0.1.0-macos-x86_64.zip
```

Only include targets that passed review. A stable GitHub release in
`joega/a-sports-app` needs tag `vX.Y.Z`, the original archives, their
`.inventory.json` files and `update.json`. The helper reads
`releases/latest/download/update.json`, verifies its signature against the
compiled key, then derives asset URLs from the signed tag and host target.
It checks sizes and SHA-256 digests again before handoff. Changing any
archive requires rebuilding its inventory and signing a new manifest.

For a local package rehearsal, set `SPORTS_TEST_UPDATE_ARCHIVE` to the
absolute archive path with its inventory beside it. From `audio`, run
`go test -mod=readonly -count=1 -v ./cmd/sign-update ./internal/appupdate`.
Confirm `TestPackagedUpdate` passed. The test uses a disposable signing key
and serves the local archive through an in-process HTTP transport. It checks
the expected release URLs, reopens the staged download and rejects a changed
file. The Qt `updater` test captures the folder request without launching a
file manager. Neither test installs a ZIP or publishes a release.

Only the per-user Linux x86-64 layout above supports in-place updates.
The helper checks the installed tree, verifies the extracted files, records
the previous selection and switches the launcher under the installer lock.
The replacement must acknowledge the expected version through a private
pipe after the window and recorder are ready. Failed startup restores the
old selection. A pending journal triggers recovery on the next managed
launch. Keep profile and recording backups separate from app rollback.

## AppImage launcher inputs

The [runtime Makefile](https://github.com/AppImage/type2-runtime/blob/fedfad51acc2860b2916a1eef32ba4a500ff31ef/src/runtime/Makefile)
links mimalloc in addition to the libraries listed in the launcher's help.
Both the Docker and chroot builds use Alpine 3.21. Its [package recipes at
the time of the launcher commit](https://github.com/alpinelinux/aports/tree/8f01bd5af18e4f66b7df105bdd7cab10de2ee1fa)
point to musl 1.2.5, mimalloc 2.1.7, zlib 1.3.2 and zstd 1.5.6.
The [notices](tools/runtime-review/) include the upstream
[musl copyright](https://git.musl-libc.org/cgit/musl/plain/COPYRIGHT?h=v1.2.5)
and [mimalloc license](https://github.com/microsoft/mimalloc/blob/v2.1.7/LICENSE).
These versions are inferred from the build inputs. Confirm the original
build environment, matching sources and static relinking materials before
distributing binaries. Recheck the notice list whenever the runtime changes.

For the per-station credit and SHA-256 report, run
`python3 tools/media-review/inventory.py --stations-only`. The full media
inventory also checks every bundled station against its credited artwork.

## Check an installed build

Use [package-appimage](bin/package-appimage) for Linux or [package-native](bin/package-native) on Windows and macOS. Run either with `--help` for staging and upgrade options.

With a deployable Qt SDK, build and install into a fresh directory. The
[desktop workflow](.github/workflows/desktop.yml) includes the native steps
for each OS, including ad hoc signing on macOS. A manual run with
`check_upgrades` enabled builds a pinned earlier revision in a separate
directory on Windows x64 and both Mac architectures. It checks the extracted
candidate against that installation using disposable profiles and recordings.
The current baseline is the last 0.1.0 development build at `28af3c1`.

Each job summarizes native CTest durations with failures first. To reproduce
the report locally, run `ctest --output-junit desktop-results.xml` inside the
build directory and pass the XML path to [ci_timings.py](tools/ci_timings.py).
The two score groups share a renderer lock. Running `live_score_tests` with
no arguments still exercises both. Package checks run independently after a
successful compile, and a failed suite still fails the job.

Offscreen tests use substitute key registrations and exercise playback state
without taking control of system media keys. On Windows and Mac, try a real
headset with the app hidden. Test pause, resume, switching stations and Stop,
then check that another player can use the keys. On Mac, inspect Now Playing
during live radio, saved playback, a seek and clip editing.

On Linux, also test the managed launcher with two trusted local AppImages
and their adjacent inventories. This runs both packages in a disposable
home with silent sample playback, checks the previous selection and
switches back and forward again. It executes both archives, so verify
their provenance before running it.

```sh
python3 tests/managed_upgrade.py /path/to/previous.AppImage /path/to/candidate.AppImage
```

```sh
cmake -S . -B build/package -DCMAKE_BUILD_TYPE=Release -DSPORTS_DEPLOY_QT=ON
cmake --build build/package --config Release --parallel 4
cmake --install build/package --config Release --prefix "$PWD/build/stage"
python3 bin/check-package "$PWD/build/stage"
```

The check compares installed notices with the checkout and verifies the
application version. Each packaging script also inspects the extracted
helper with Go and saves a file inventory
beside the archive and checksum. Use the matching checkout for package tests.

The check clears SDK search paths, starts the installed app from a temporary
directory, decodes every background and its glass sample, captures three
views and tests local playback on silent output. It also runs a loopback
recording, restores a deliberately truncated test library, reconnects a moved
file, verifies playback and rolls back the test profile. It requires Python
with assertions enabled and uses only temporary data.

For an upgrade rehearsal add `--previous /path/to/previous-install` to
`bin/check-package`. Use a trusted, extracted package for the same OS and
architecture. That installation creates and activates the fixture profile.
The candidate then opens it, checks favorites, active rules, saved progress,
alerts and speaker delays, recovers the library and rolls back. Linux also
tests an older login recorder during a capture and updates its private helper
while idle under an isolated service manager. Both installations remain in place.

On Linux, measure startup and cycle the artwork using the same build’s
test driver and the installed Qt libraries. Keep the matching SDK available
for the driver's Qt Test library. The app package excludes test modules.
Add `--motion` for crossfades.

```sh
bin/benchmark-artwork build/stage --tests build/package/live_score_tests
```

### Make a Linux test archive

On Linux x86-64, use the Release build from the previous section. The
[packaging script](bin/package-linux) stages into an empty directory,
archives the tree with normalized timestamps and ownership, then extracts it
under a path with spaces and accented characters. It runs the installed
checks on that copy before saving the archive and SHA-256 file. Supply a new
output directory for every run.

```sh
bin/package-linux build/package build/release-1
(cd build/release-1 && sha256sum -c a-sports-app-linux-x86_64.tar.gz.sha256)
```

Add `--previous /path/to/previous-install` to rehearse an upgrade. The
default archive timestamp is the Unix epoch. Set `SOURCE_DATE_EPOCH` for
a fixed release timestamp. Repeat packaging from the same binaries with
the same GNU tar, gzip and file modes to compare checksums. A checksum
detects changes to a local copy. Public distribution still needs signing,
license review and testing on other systems.

## Where to make changes

- [Window setup](src/backend.cpp) registers the QML types and installs
  per-window image providers. The [UI build rules](ui/CMakeLists.txt) keep
  the deployment scan focused on production views. The original demo and
  local MP3 remain offline tests for layout and audio.
- [Score fixtures](scores/tests) exercise providers, imported preferences
  and dialogs. Keep their mock window properties in sync with
  [Main.qml](ui/Main.qml). [QuickItems](tests/QuickItems.h) finds the visible
  player when both the dock and Radio have controls with the same name.
- [Recorder fixtures](tests/recorder_helper.py) share a bounded client for
  the audio helper. Keep stream URLs, library contents and full protocol
  replies out of failure logs. [Diagnostics](src/diagnostics.cpp) exports
  only a reviewed list of status messages.
- [Profile](src/profile.h) and [station](src/stations.h) limits apply to
  both live writes and import checks. The legacy adapters handle source
  formats separately. Run `bin/test` after changes to either path.
