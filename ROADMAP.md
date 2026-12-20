# A Sports App — from visual preview to everyday use

**Keep the window we have. Make one game and one station work together first.** The first build worth using should let you follow a real Bruins game, listen to your chosen Boston station, rewind 30 seconds, hide the result and switch to compact mode without losing audio. Use a Red Sox game at Fenway for the equivalent baseball check. Either game can be replayed from fixtures when out of season.

The prototype at `45896d6` is the visual baseline. The milestones below are ordered by what you can try after each one. A working live build comes before the full recording library, desktop extras and migration. Keep both existing apps usable until the replacement passes the checks at the end.

[Following at Fenway](docs/following.png) · [Hockey](docs/hockey.png) · [Boston Radio](docs/radio.png) · [Compact at 480 × 320](docs/compact.png)

## What ships when

| Milestone | What you can do | Depends on |
| --- | --- | --- |
| 0 · Visual preview ✓ | Explore five tabs, three scenes and compact mode with sample data on Linux | [Current prototype](README.md) |
| 1 · Portable foundation (Linux verified) | Run the same preview with interchangeable data sources and test the audio connection on each OS | 0 |
| 2A · Real radio | Listen, retune, pause and rewind from any view | 1 |
| 2B · Real scores | Follow a team, open a matchup and browse live results | 1, independent of 2A |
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

**Linux progress** · `255be15` adapted Yakker's [audio engine](audio/README.md). WEEI and 98.5 both delivered decoded audio on silent output. Loopback tests cover MP3, AAC, HLS, reconnect, a stopped output device and the private five-minute rewind buffer. Go tests passed three times, including a separate race detector run. `4ab2c53` added Qt command acknowledgments and rejected stale replies after retuning.

- [x] Start with WEEI and 98.5 The Sports Hub, plus local streams for repeatable tests. Reuse Yakker's streaming, decoding, device output, reconnect handling and disk-backed rewind. Exercise MP3, AAC and HLS separately. A failed station should leave browsing available.
- [ ] Drive the [player](ui/Player.qml) and [waveform](ui/Waveform.qml) from actual engine state. Wire volume, mute, pause, resume, 30-second skips, scrubbing, buffered time, delay and Go live. Share one session across the radio page, footer and compact window. Switching pages must never tune a station.
- [ ] Show connecting, buffering, interrupted and retry states. Discard late events after retuning. Make controls reflect acknowledged state. Hide unfinished recording actions in live mode until they work.

**Pass when** you can pause a real stream, switch between all five tabs, shrink the window, resume at the same point and return to live. Test retuning during reconnect and unplugging an output device. An audio failure must leave scores usable.

## 2B · Make Following trustworthy

**Linux progress** · `06a27c8` added storage and validation for ordered team favorites, enabled and followed leagues, and expiring game watches. [Profile tests](tests/profile.cpp) cover reopening, invalid values and watch limits.

- [ ] Start with NHL and MLB to cover both featured scenes and both provider paths. Bring over Sportray's desktop score service, normalized game models, league catalog, transport, request pacing, freshness rules, MLB fallback and their tests. Keep one poller for all views. Preserve the Linux shared request limits during coexistence.
- [ ] Make team selection, favorite order, league enablement, league following and temporary watches persistent. Feed Following, Scores and compact mode from the same snapshot. Replace the sample slate arrows with actual date navigation. Support scheduled, live, final, postponed, empty and stale states.
- [ ] Make the featured game a deliberate choice. Otherwise prefer a live favorite, then the next scheduled favorite. On an off day show the next matchup or a station shortcut. Never interrupt a manually selected game or retune the radio when another game starts.
- [ ] Keep provider-supplied TV listings separate from station choices. Show local team artwork when available and a clean abbreviation fallback otherwise.

**Pass when** two views agree after a correction, reconnect, midnight rollover or provider outage. Reopening a window adds no polling. A paused provider leaves the last good result visibly dated and other leagues responsive. Replay each transition without a live game.

## 3 · Combine the experiences

This is the first build to use alongside Yakker and Sportray on an ordinary game night.

- [ ] Let a team have preferred stations and a matchup have a one-time override. A game action says **Listen to WEEI** or **Choose station**. A preferred station may carry different programming online. Only promise access to the station. Ordinary sports talk works without selecting a game.
- [ ] Preserve manual **Hide score** and global spoiler mode. Offer **Protect this game while listening** when pairing audio. On pause or rewind, shield the linked game across the header, rows, details, compact mode, ticker, library titles and alerts. Suppress queued notifications and indirect result clues. Keep unrelated games readable unless global protection is on.
- [ ] Never infer the score at the audio playhead. A stream can lag the scoreboard even at its live edge. Offer **Reveal score** explicitly, keep protection through reconnects and restarts, and let listeners finish a recording before revealing a result.
- [ ] Apply a single scene policy. Following and compact use the featured matchup. Radio uses the station city. Prefer a matching venue, then a suitable sport or city scene, then neutral artwork. Keep the scene steady through score changes. Ship the three existing scenes and neutral fallback first. Add curated art in small batches after reviewing full and compact crops. Never label Fenway as another ballpark or show Boston as every station's home.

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

Run the native builds above when a host is available. Linux development can continue with the small Boston station set in 2A and the NHL/MLB fixtures in 2B. Retain both offline modes for visual review and repeatable playback tests.
