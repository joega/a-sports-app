# A Sports App — from visual preview to everyday use

**Keep the window we have. Make one game and one station work together first.** The first build worth using should let you follow a real Bruins game, listen to your chosen Boston station, rewind 30 seconds, hide the result and switch to compact mode without losing audio. Use a Red Sox game at Fenway for the equivalent baseball check. Either game can be replayed from fixtures when out of season.

The prototype at `45896d6` is the visual baseline. The milestones below are ordered by what you can try after each one. A working live build comes before the full recording library, desktop extras and migration. Keep both existing apps usable until the replacement passes the checks at the end.

[Following at Fenway](docs/following.png) · [Hockey](docs/hockey.png) · [Boston Radio](docs/radio.png) · [Compact at 480 × 320](docs/compact.png)

## What ships when

| Milestone | What you can do | Depends on |
| --- | --- | --- |
| 0 · Visual preview ✓ | Explore five tabs, three scenes and compact mode with sample data on Linux | [Current prototype](README.md) |
| 1 · Portable foundation (Linux verified) | Run the same preview with interchangeable data sources and test the audio connection on each OS | 0 |
| 2A · Real radio (Linux playback verified) | Listen, retune, pause and rewind from any view | 1 |
| 2B · Real scores (Linux verified) | Follow a team, open a matchup and browse live results | 1, independent of 2A |
| 3 · First daily build | Pair a station with a game and listen without spoilers | 2A + 2B |
| 4 · Complete sports and radio views | Use the wider catalogs, schedules, standings, ticker and alerts | 3 |
| 5 · Recording and library | Record from a matchup, schedule a show, resume, bookmark and clip | 3, plus schedules from 4 |
| 6 · Personal migration and release | Bring over existing data, validate packaged builds and switch over safely | 4 + 5 |

**Tracking rule.** Mark a milestone complete when its user check passes. Record the commit, platform and evidence alongside it. Track readiness by platform. Linux can advance to personal testing while native Windows or macOS checks are pending. Make small local commits that leave the preview runnable.

## 1 · Keep the design, separate the data

**Try it on Linux** · Run `./build/a-sports-app --mode sample` after [building](README.md#try-it). Press Play, choose a matchup and switch to compact mode. The [sample player](docs/sample.png) gets its waveform and playhead from the [local MP3](audio/ballpark.mp3). Stations and scores are still previews. Use `--mode demo` for the original simulation.

- [x] `3cdfdf0` moved fixtures, selections and playback out of [Main.qml](ui/Main.qml) into a shared [session](ui/Session.qml), [catalog](ui/DemoCatalog.qml) and [demo player](ui/DemoPlayer.qml). Stable IDs keep the game independent of the selected station. The [interaction tests](tests/ui.cpp) verify one session across views.
- [x] `35e8add` kept demo mode offline and isolated from sample preferences. Navigation, shortcuts and captures still work with no helper. The final Linux captures matched all four baseline images pixel for pixel.
- [x] `6e64e69` and `21f887b` added the [Go helper](audio/README.md) and its native build. A clean Git archive built without sibling projects. The Qt-only build passed all three applicable suites without the helper.
- [x] `35e8add` connected Qt to Go over private versioned pipes. [Protocol tests](tests/audio.cpp) cover incompatible replies, interruptions, stalls and restart. The [sample UI test](tests/sample.cpp) exercises Retry, waveform data, playback, compact mode, seeking, mute, Stop and restored settings. Raw audio stays in Go.
- [x] `6b7c175` and `35e8add` added an atomic, single-writer [profile](src/profile.cpp). Qt persists game and station selections, station favorites, volume, motion and contrast. The format preserves team favorites and game-to-station links for later editors. Go will own rewind files, recordings and schedules when those features arrive.
- [x] `139d8b4` added [desktop CI](.github/workflows/desktop.yml) and an [installed-package check](bin/check-package) that runs away from the source tree. `3f9b346` included the plugin used for tooltips. Develop on current Qt. Qt 6.8.3 is a compatibility check, with no upper version pin.
- [ ] Run native Windows and macOS jobs and verify local playback through real devices on those platforms. The workflow was linted locally. No remote is configured for a hosted run.

| Target | Phase 1 evidence |
| --- | --- |
| Linux x86-64 | All six suites passed with Qt 6.12.1 and 6.8.3. Both installed SDK builds rendered Following, Radio and Compact, loaded SVG, WebP and fonts, and played, paused and stopped the MP3 on silent output and the muted native device under Wayland. The staged Qt 6.12.1 build logged a desktop portal app-ID warning outside the launcher install path. |
| Windows x64 | CI configured for MSVC Qt and GCC for cgo. Awaiting native results. |
| macOS Apple Silicon and Intel | CI configured for both architectures, including app signing for the local check. Awaiting native results. |

**Pass when** the same UI can switch between deterministic fixtures and a local helper without changing a screen component. For each target, confirm a clean install can start, pause and stop a sample before marking it ready. The demo still works without a network, the helper or either original repository.

## 2A · Give the player real sound

**Try it on Linux** · [Build and launch live mode](README.md#try-it). Press Play for WEEI. Pause, switch tabs and press Ctrl+E. Resume, rewind, return to live and tune 98.5 The Sports Hub. Changing the featured game leaves playback alone. Online programming varies by broadcaster.

- [x] `255be15` and `07b197b` brought over Yakker’s [transport and decoder paths](audio/README.md), including MP3, AAC, HLS and recovery when joining between AAC frames.
- [x] `ffbe551` restored Yakker’s **30-minute rewind**. The last two seconds stay in PCM. Older audio uses 128 kbit/s Opus in a private temporary file. Background reads and checksums keep disk access outside the output callback. CMake builds the pinned codec from source.
- [x] `4ab2c53` and `8d41171` connected [controls](ui/Player.qml) and [waveform](ui/Waveform.qml) to one acknowledged session. Volume, mute, pause, resume, 30-second skips, scrubbing, buffered time, delay and Go live work across views. Superseded replies are ignored. Live mode hides Record and Clip.
- [x] `54d22aa` adapted Yakker’s output supervisor. A stopped or stalled device reopens independently of the stream. An established connection retries through an outage and preserves a paused cursor within the history limit. An initial failure offers Retry after four attempts.
- [x] `b1419a6` added the [opt-in public station check](tests/live_audio.cpp). Both stations played through a muted native Linux device. WEEI held its cursor through all five tabs and compact mode, resumed and returned to live. The local suite also retuned during reconnect, forced a terminal error and retried. Scores stayed accessible without a working helper.
- [ ] Physically unplug and reconnect an output device during playback and pause. Stop, stalled callback and reopen failures have automated coverage. Audible listening and a physical device change still need a listener.
- [ ] Repeat the native playback and device checks on Windows and macOS.

**Performance evidence** · The [accelerated soak](audio/README.md#offline-tests) ran 12 full wraps, about six hours of synthetic stereo. The file stayed bounded at 28,917,760 bytes. Retained packets, the PCM tail, waveform and sampled playback matched the in-memory reference. On the Linux test machine a 192-bin full-history waveform took about 42 μs and a 20 ms live render about 1.9 μs, both with zero allocations in the measured operation. These are helper benchmarks. A real-time endurance run with recording remains in Phase 5.

## 2B · Make Following trustworthy

**Try it on Linux** · Open [Scores](docs/live-scores.png), choose **Teams** and pick favorites. Click a row to feature that game or **Watch** to put it in Following. Use the arrows to browse dates and click the date to return to today. **Auto-select** clears a manual selection. The initial live profile follows the Bruins and Red Sox and keeps both leagues enabled.

- [x] `f541813` and `51e2e29` adapted [Sportray’s score service](scores/README.md), models, provider fixtures and shared Linux request limits. One service handles official NHL scores and ESPN MLB, with MLB StatsAPI fallback. Each league keeps its last good data, refresh schedule, cooldown and timestamp. Overnight games survive day changes and date browsing.
- [x] `06a27c8`, `8d41171` and `9344dca` added persistent ordered favorites, enabled and followed leagues, manual game selection and expiring watches. Sportray’s selector deduplicates games. The featured game favors a live favorite, then an upcoming favorite. An empty day offers Radio and Scores.
- [x] Following, Scores and compact mode share the same game state. The [UI tests](tests/live_scores.cpp) and [provider tests](scores/tests) exercise scheduled, live, final, postponed, empty and stale slates, corrections, recovery, rollover, pacing and fallback. `d4296fd` clarified the dated stale label and checked that corrections keep the same list model.
- [x] Provider TV listings stay separate from radio. Use local NHL logos, available MLB logos and abbreviation fallbacks. Use Fenway only when the venue matches. Other baseball parks get neutral scenery.
- [ ] Run the native score and network checks on Windows and macOS.

**Provider check** · Linux received current responses from the NHL and MLB feeds, including an empty offseason baseball slate. Fixtures exercised active baseball games and fallback. Across MLB providers the service can preserve a game ID when the same cached date contains a unique match on teams and start time. A restart, reschedule or ambiguous doubleheader can break that match. Revisit this before relying on automatic game links.

### Phase 2 build checks

All ten suites passed on Linux with Qt 6.12.1 and 6.8.3. The separate Qt-only build passed six suites. Go vet and the race detector passed. A clean Qt 6.8.3 build downloaded and verified Opus, installed to a path containing spaces, passed the package check and fetched scores over TLS. `1277f0a` made demo captures repeatable. Following, Hockey, Radio and Compact matched the original references pixel for pixel on Qt 6.12.1. Native Windows and macOS results are pending.

## 3 · Combine the experiences

**In progress on Linux** · `89d5c96` validates team preferences, game protections and global spoiler mode in the atomic profile. `e63a76b` added [game identity](ui/GameIdentity.js) across provider changes and a [shared scene policy](ui/Scenes.js). Profile and score suites passed. An uncertain same-day MLB rematch is shielded conservatively. A station override only follows an exact ID or a unique time and team match. If both IDs and the slate date change, the app cannot safely infer a reschedule.

- [ ] Let a team have preferred stations and a matchup have a one-time override. A game action says **Listen to WEEI** or **Choose station**. A preferred station may carry different programming online. Only promise access to the station. Ordinary sports talk works without selecting a game.
- [ ] Preserve manual **Hide score** and global spoiler mode. Offer **Protect this game while listening** when pairing audio. On pause or rewind, shield the linked game across the header, rows, details, compact mode, ticker, library titles and alerts. Suppress queued notifications and indirect result clues. Keep unrelated games readable unless global protection is on.
- [ ] Never infer the score at the audio playhead. A stream can lag the scoreboard even at its live edge. Offer **Reveal score** explicitly, keep protection through reconnects and restarts, and let listeners finish a recording before revealing a result.
- [x] Apply a single scene policy. Following and compact use the featured matchup. Radio uses the station city. Prefer a matching venue, then a suitable sport or city scene, then neutral artwork. Keep the scene steady through score changes. Ship the three existing scenes and neutral fallback first. Add curated art in small batches after reviewing full and compact crops. Never label Fenway as another ballpark or show Boston as every station's home.

**Game-night check.** Select Bruins–Leafs, choose 98.5, protect the game, pause, let a replayed goal arrive, rewind and switch to compact. Verify silence from alerts and no score leak. Return to live, reveal once, browse Scores and retune to WEEI. Repeat with baseball and a simulated outage of each service. Record a new set of screenshots using the original fixture data for direct comparison.

## 4 · Restore the rest of the daily tools

- [ ] **Sportray.** Add NBA, NFL, NCAA football, NCAA men's basketball, Premier League and MLS. Restore game details, period or inning summaries, available stats, optional odds, standings where supported, calendar, recent results and upcoming schedules. Keep coverage and freshness visible when results are partial.
- [ ] **Yakker.** Restore the 37-station catalog, search, filters, favorites, custom streams, metadata, sleep timer and live-only or 5/15/30-minute rewind. Preserve news and talk stations alongside sports.
- [ ] **Desktop.** Add one tray or menu-bar presence, media keys, optional ticker, quiet hours, pregame reminders, score and final alerts with deduplication. Reuse the existing session and score snapshot. Provide in-app controls where a desktop integration is unavailable. Offer a thin Omarchy companion after the standalone paths work.

**Pass when** the same favorites, watches, audio and alerts survive closing and reopening the main window according to the chosen background policy. Test reduced motion, keyboard-only operation, restart, sleep and wake. Avoid duplicate notifications while the original apps are active.

## 5 · Bring back the DVR

- [ ] Port Yakker's recorder and library with its recovery and storage tests. Start with manual record, stop, saved playback, resume, speed, bookmarks and interrupted parts. Allow listening to station A while recording B without disturbing A's rewind history.
- [ ] Add one-time and weekly schedules, time zones, padding, conflicts, space limits, missed-run explanations and recovery. From a matchup, prefill the station, title and time. Confirm the end time, overtime padding and any changed start before saving. Explain when the computer must stay awake.
- [ ] Restore clipping from live history and saved audio, range preview, Opus export, rename, reveal and reconnect moved files. Distinguish removing an entry from deleting audio.
- [ ] Make closing a window, continuing in the background and quitting explicit. Keep the session owner alive for background playback or recording. If a separate login recorder is needed, establish exclusive ownership and handoff before enabling it. Never run two schedulers on the same library.

**Pass when** an eight-hour listening and recording run finishes without lost audio during normal operation, duplicate jobs, unbounded memory growth or leftover helpers. Separately test forced exit, low disk, disconnects, clock changes and recovery. Report gaps honestly and verify every saved export can be reopened.

## 6 · Move personal data safely

1. **Preview the import.** Inventory Sportray desktop and widget profiles separately, then Yakker desktop and legacy widget data. Show counts, duplicates, conflicting IDs, unavailable files and required disk space. Let the user choose which source wins.
2. **Stage a copy.** Back up metadata and audio independently. Import into an isolated new profile. Preserve favorite ordering, custom stations, watches that still apply, settings, recordings, clip links, bookmarks, resume positions and schedules. Keep imported schedules paused and avoid replaying old alerts.
3. **Verify and repeat.** Re-importing the same source must not duplicate entries. Compare counts and sample original versus imported playback, including a multipart recording. Handle moved paths explicitly. Referenced originals stay read-only until copied and verified.
4. **Switch over deliberately.** Stop matching legacy rules and alerts before enabling new ones. Run through a full weekly schedule cycle. To roll back, disable the new jobs and alerts, then restore the previous apps' settings. Preserve new captures separately. Retire the old apps only after the owner is satisfied.

## Platform checks throughout

| Target | Proposed package | Native checks before calling it supported |
| --- | --- | --- |
| Linux x86-64 | AppImage | Omarchy/Wayland and another Linux desktop without Quickshell, audio devices, MPRIS, notifications, tray absence, tiled and floating windows |
| Windows x64 | ZIP initially | Native audio and device changes, media keys, tray, notification activation, Unicode paths, file locking and cleanup after exit |
| macOS Apple Silicon and Intel | Separate app bundles initially | Both architectures, Core Audio, media controls, menu bar, close/reopen, permission prompts and helper signing |

Run fixture and contract tests on every change. Test clean packages without development tools or sibling checkouts. Use real desktop sessions for audio, sleep, notifications and window behavior. Cross-compilation, Wine and offscreen tests provide additional evidence only. Track signing, notarization where applicable, dependency notices, artwork rights and a single update path before public distribution.

## Engineering decisions to preserve

| Area | Proposed approach and source evidence |
| --- | --- |
| Presentation | Keep this repository's Qt Quick shell, glass cards, compact layout and C++ rendering. Use A Weather App's separation of presentation and services. Its Linux-specific socket code stays outside the portable path. |
| Scores | Adapt Sportray `546a494` from `desktop/ScoreService.qml`, `HttpTransport.cpp`, `ProviderGate.cpp`, `model/` and `providers/`. Retain the fixture suites. Its desktop CMake project targets Qt 6.8 and adds Network and Widgets. Keep D-Bus and Wayland features conditional. |
| Audio | Extract from Yakker `d1449db` using `tools/go-player/engine`, `internal/recording` and the session logic in `tools/desktop`. Account for Go internal-package boundaries, local module replacements, cgo and native codec libraries. Preserve source notices and pin imported revisions. No dependency on a developer's checkout. |
| Qt ↔ Go | Start with a bundled helper launched by Qt using private process pipes and bounded, versioned JSON messages. Yakker's existing desktop bridge uses Go-specific encoding and Gio types. Send commands, request IDs, errors and compact state updates including waveform peaks. Keep stream URLs out of logs. Handle incompatible versions, timeouts, cancellation and unexpected exit. |
| Visual quality | Compare the four baseline captures on every visual change, including 1400 × 1120, 480 × 320, a narrow tiled window and high DPI. Check real long names, missing logos, offline information, masked results, contrast and resizing. Measure startup, idle CPU, memory and playback stability before adding more art or animation. |

## Next implementation steps

Start Phase 3 with an explicit team station preference, a per-game override and the game-night check above. Keep manual score masking available while adding persistent spoiler protection. Verify physical output changes on Linux and run the native desktop jobs as hosts become available. Keep both offline modes and the original apps available throughout.
