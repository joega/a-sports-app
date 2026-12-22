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
| 3 · First daily build (Linux verified) | Pair a station with a game and listen without spoilers | 2A + 2B |
| 4 · Complete sports and radio views (Linux field checks) | Use the wider catalogs, schedules, standings, ticker and alerts | 3 |
| 5 · Recording and library (Linux endurance verified) | Record from a matchup, schedule a show, resume, bookmark and clip | 3, plus schedules from 4 |
| 6 · Personal migration and release (Linux profile active, weekly trial pending) | Bring over existing data, validate packaged builds and switch over safely | 4 + 5 |
| 7A · Live alerts and ticker (Linux verified) | Browse other dates without losing today’s games, customize alerts and review prior Sportray settings | 4 + 6 |
| 7B · Unattended recording (Linux verified in isolation) | Keep schedules running after quit, check recorder health and recover library metadata | 5 + 6 |
| 7C · Scores and schedules (Linux verified) | Browse a combined agenda, open separate score windows, check the feeds and inspect pregame form | 4 + 7A |
| 7D · Radio and Library (Linux verified) | Pick stations in compact mode, trim clips precisely and diagnose playback privately | 5 + 7B |
| 8 · City and venue artwork (station coverage and 8D verified on Linux) | See local scenery for all 37 stations and games across 19 markets | 7D |
| 9A · Layout and visual consistency (Linux verified, personal review pending) | Move between games, radio and saved audio with consistent spacing and a visible paired matchup | 8 |
| 9B · Screen refinement (Linux verified, desktop review complete) | Keep the game legible in a tiled window and distinguish live, saved and recording audio | 9A |
| 9C · Performance and reliability (Linux fixtures verified, field checks pending) | Keep radio, recordings and scores running efficiently while switching views or working in the background | 7D |
| 9D · Release and data protection (Linux package verified) | Upgrade a packaged installation, recover a damaged library and keep recording through a game | 9C |
| 9E · Maintainability (Linux verified) | Keep builds repeatable and diagnostics useful without exposing personal data | 9D |
| 10A · Speaker selection (Linux virtual outputs verified, listening check pending) | Send live and saved audio to an output connected to this computer | 9E |
| 10B · Google Cast (Linux discovery and simulator verified, listening check pending) | Discover nearby TVs and speakers and play the app’s audio through one of them | 10A |
| 10C · Sonos (Linux transport verified, listening check pending) | Play live and saved audio on a Sonos room or existing group | 10B |
| 10D · AirPlay (Linux discovery and simulator verified, TV check pending) | Find compatible audio receivers and enter an on-screen pairing code | 10A |
| 10E · Saved speakers and live delay (Linux isolated checks passed, listening check pending) | Reconnect a saved speaker and match the radio broadcast to the TV picture | 10A–10D |
| 11A · Functional parity audit (review complete) | Compare everyday tasks against Yakker and Sportray and identify what still matters before switching | 7 + 9B + 10E |
| 11B · Game radio (Linux and live WBNS check verified) | Check the Listen choices against game broadcasts and online restrictions | 11A |
| 11C · Performance and endurance (Linux automated checks passed) | Resume interrupted shows and verify extended listening, simultaneous recording and recovery | 11A + 9C |
| 11D · Real-world qualification (weekly trial underway) | Complete the weekly trial with speakers, alerts and unattended recordings | 11B + 11C |
| 11E · Cross-platform release (private candidate reviewed, native checks pending) | Verify native packages, upgrades and rollback on the target systems | 11D before release |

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
- [x] Provider TV listings stay separate from radio. Use local team logos and abbreviation fallbacks. Use Fenway only when the venue matches. Other baseball parks use the generic ballpark.
- [ ] Run the native score and network checks on Windows and macOS.

**Provider check** · Linux received current responses from the NHL and MLB feeds, including an empty offseason baseball slate. Fixtures exercised active baseball games and fallback. Across MLB providers the service can preserve a game ID when the same cached date contains a unique match on teams and start time. A restart, reschedule or ambiguous doubleheader can break that match. Revisit this before relying on automatic game links.

### Phase 2 build checks

All ten suites passed on Linux with Qt 6.12.1 and 6.8.3. The separate Qt-only build passed six suites. Go vet and the race detector passed. A clean Qt 6.8.3 build downloaded and verified Opus, installed to a path containing spaces, passed the package check and fetched scores over TLS. `1277f0a` made demo captures repeatable. Following, Hockey, Radio and Compact matched the original references pixel for pixel on Qt 6.12.1. Native Windows and macOS results are pending.

## 3 · Combine the experiences

**Try it on Linux** · Open [live mode](README.md#try-it) and choose a matchup. Use **Listen** for a matched station or **Details → Radio** to save a game or team preference. Turn on **Settings → Spoiler mode for all games** before browsing if you want every score hidden.

- [x] `89d5c96` and `8d24392` added validated profile settings and [game-to-station pairing](ui/GameRadio.qml). A game override takes precedence over team choices. The app suggests a station and waits for confirmation. It makes no claim that the online stream carries the game. Station-only listening still works.
- [x] `8d24392` adapted Sportray’s [spoiler presentation](scores/model/SpoilerPresentation.js). Following, Scores and Compact use the same safe matchup fields. Protected games omit the score, clock, period, live indicator, terminal status and status-dependent Watch controls. Unrelated games stay readable. Global mode allows session-only reveals.
- [x] Pausing, rewinding or scrubbing backward protects the linked game, even if initial protection was off. A change to the featured game never retunes audio. Go live, Stop, retuning, reconnecting and reopening the app never reveal a protected result. Only **Reveal score** does. The app never estimates the score at the audio playhead.
- [x] `1c16e51` keeps the featured matchup stable when masking, clears visible and pending game notices, and retries failed protection writes. An unsaved setting stays visible with a warning. `d2ea013` added the return link from Radio and the paired station label.
- [x] `e63a76b` centralized [scene selection](ui/Scenes.js) and [game identity](ui/GameIdentity.js). Radio uses the station city. Following and compact prioritize the featured venue or sport. A missing venue on a refresh preserves the current scene. Games without a venue scene use their sport’s generic venue. Unknown radio cities keep the neutral gradient.
- [ ] Recheck native Windows and macOS builds on those hosts. Linux checks cover delayed playback, ticker and alert redaction and protected Library titles.

**Game-night check passed on Linux** · [Player tests](tests/live_audio.cpp) replayed Bruins–Leafs with 98.5 and Red Sox–Yankees with WEEI. Both used controlled score changes and local streams through the real helper. They paused, rewound 30 seconds, visited Radio and compact, interrupted both feeds, returned to live, revealed a final, switched stations and verified the same-station rewind history. [Score tests](tests/live_scores.cpp) covered three launches, MLB provider changes, global exceptions, failed writes and cancellation of queued in-app results. The separate public station check passed at zero volume on a native device. All ten suites passed on Linux Qt 6.12.1 and 6.8.3, including a separate staged package check on 6.8.3.

| Original matchup fixtures in live mode | Choose station | Protected Following | Paired Radio | Compact |
| --- | --- | --- | --- | --- |
| Bruins and Maple Leafs | [Choose 98.5](docs/phase3/nhl-choose.png) | [Arena](docs/phase3/nhl-protected.png) | [98.5](docs/phase3/nhl-radio.png) | [Hockey](docs/phase3/nhl-compact.png) |
| Red Sox and Yankees | [Choose WEEI](docs/phase3/mlb-choose.png) | [Fenway](docs/phase3/mlb-protected.png) | [WEEI](docs/phase3/mlb-radio.png) | [Baseball](docs/phase3/mlb-compact.png) |

The four original demo captures still match the references pixel for pixel on Qt 6.12.1. The images above use fixture teams and scores, real playback controls and a local MP3 waveform. See [capture instructions](README.md#test-playback-and-rendering).

**Identity and storage limits** · An uncertain same-day MLB rematch is protected conservatively. A station override follows an exact ID or a unique time and team match. If both IDs and the slate date change, the app cannot safely infer a reschedule. Game overrides and individual protections each have a 512-entry limit within the shared 64 KiB profile. Revisit retention and management of older entries before migration. Never silently drop protection to free space.

## 4 · Restore the rest of the daily tools

**Try it on Linux** · Open [Teams](docs/phase4/leagues.png) to enable more sports, select a game’s [Details](docs/phase4/details.png), then choose a team for its [schedule](docs/phase4/schedule.png). In [Radio](docs/phase4/directory.png) try **Listening options**. Open [Settings → Desktop and alerts](docs/phase4/desktop.png) for background listening, the [ticker](docs/phase4/ticker.png) and notifications.

`eefe737` added validated league, odds, rewind and desktop preferences. `0312f0a` brought over Sportray’s eight league providers, game detail parsing and 269 catalog teams. NHL and MLB remain the default selection. Open Teams to enable more leagues.

- [x] **Sportray.** Add NBA, NFL, NCAA football, NCAA men's basketball, Premier League and MLS. Restore game details, period or inning summaries, available stats, optional odds, standings where supported, calendar, recent results and upcoming schedules. Keep coverage and freshness visible when results are partial.
  - `b81d450`, `eb2c854`, `10e9800` connect the calendar, team schedules, six leagues with standings, matchup details and manual refresh. The integrated live-score, profile, sample and preview tests passed on Linux.
- [x] **Yakker.** Restore the 37-station catalog, search, filters, favorites, custom streams, metadata, sleep timer and live-only or 5/15/30-minute rewind. Preserve news and talk stations alongside sports.
  - `c1758c0`, `f89469c`, `eb2c854` bring in Yakker’s station catalog and artwork, an editable local directory, filters, ICY titles, sleep timer and adjustable history. `b865c31` tested keyboard tuning, create/edit/remove, program title suppression, all history lengths and sleep expiry with a local stream. WEEI and 98.5 also played on a muted native device.
- [x] **Desktop.** Add one tray or menu-bar presence, media keys, optional ticker, quiet hours, pregame reminders, score and final alerts with deduplication. Reuse the existing session and score snapshot. Provide in-app controls where a desktop integration is unavailable. Offer a thin Omarchy companion after the standalone paths work.

  - `9a211ce`, `0b823ad` and `4e7881d` connect tray actions, focused media keys, optional Linux MPRIS, local profile activation, protected ticker rows and deduplicated Following alerts. Tests cover quiet windows across midnight, reduced motion, close/reopen, tray loss, profile restart, suppression after stale data and failed saves. `8c615dd` adds a separate [Omarchy companion](integrations/omarchy/README.md), checked offscreen and on a private bus.
- [x] **Public provider check.** On December 19, 2026, all eight scoreboards reported fresh data, including two empty slates. The live Bruins schedule contained 17 games. NHL, MLB, NFL, NBA, Premier League and MLS standings returned 32, 30, 32, 30, 20 and 30 teams respectively. The [opt-in test](scores/checks/tst_PublicProviders.qml) uses the same shared request limits as the app.
- [x] **Window and audio checks.** `75225da` verified the same live player keeps buffering while hidden and receives pause, seek, volume and resume commands in the background. On Omarchy/Wayland, a temporary live profile registered with the system tray. Hide left the ticker visible, a second launch reopened the same session, and Quit released its lock. A private Linux notification daemon received one synthetic alert from the native tray service. The development launch printed a portal app-ID registration warning.
- [x] **Compatibility.** All 11 Linux suites passed on Qt 6.12.1 and 6.8.3 after `7f0530a`. The 6.8.3 Qt-only build passed seven suites. The staged package rendered the three test views and ran the bundled sample helper. The four original demo captures matched pixel for pixel. `26bb54c` keeps keyboard navigation within the open panel. Checks cover station search and tuning plus Tab and Space in Desktop and alerts.
- [ ] **Field checks.** Confirm notification presentation in the real desktop shell, hardware media keys and suspend/resume during a listening session. Check the optional widget on a live bar if desired. Repeat the desktop checks on Windows and macOS. Background mode, alerts and the ticker start off. Enable notifications in only one app while testing alongside Sportray. Separate profiles do not share delivery history.

**Pass when** closing and reopening keeps favorites, watches, playback and alert state according to the selected background policy. A full quit should restore selections silently on the next launch.

## 5 · Bring back the DVR

**Try it on Linux** · Run `./build/a-sports-app --mode live --view library`. In Radio, play WEEI, press **Record**, and choose 98.5. Check the [active recording](docs/phase5/recording.png), then stop it in Library and [play the saved audio](docs/phase5/library.png). Open a matchup’s **Details** to [schedule the broadcast](docs/phase5/matchup.png). See the [DVR guide](README.md#record-and-replay) for storage and shutdown behavior.

**Engine** · `9b75512` adapts Yakker’s scheduler, storage checks, single-writer index and recovery logic. Manager tests passed with Go’s race detector on Linux. Windows and macOS manager test binaries cross-compiled. `f2c9470` brings over the native recorder, pitch-preserving saved playback and frozen cuts, with a pinned libopusenc build. Focused tests include a synthetic twelve-hour seek, interrupted files and reopening exports. The live recorder uses a dedicated app library. Only the offline importer reads Yakker indexes.

- [x] Port Yakker's recorder and library with its recovery and storage tests. Start with manual record, stop, saved playback, resume, speed, bookmarks and interrupted parts. Allow listening to station A while recording B without disturbing A's rewind history.
- [x] Add one-time and weekly schedules, time zones, padding, conflicts, space limits, missed-run explanations and recovery. From a matchup, prefill the station, title and time. Confirm the end time, overtime padding and any changed start before saving. Explain when the computer must stay awake.
- [x] Restore clipping from live history and saved audio, range preview, Opus export, rename, reveal and reconnect moved files. Distinguish removing an entry from deleting audio.
- [x] Make closing a window, continuing in the background and quitting explicit. Keep the session owner alive for background playback or recording. If a separate login recorder is needed, establish exclusive ownership and handoff before enabling it. Never run two schedulers on the same library.

**Linux integration** · `c370c17` and `b7311df` connect the recorder to the live helper and cover its commands. The [forced-exit test](tests/recorder_recovery.py) killed the owner during a scheduled capture. A second owner was refused, the original bytes survived, one new part was linked and both parts reopened. Manager tests cover low space, time changes, padding, missed jobs and restart. `a045b17` adds a Linux portal picker with a manual path fallback, native dialogs on Windows and macOS, and reveal in folder. Linux tests use a private test portal.

**Qt workflow** · `866a5f9` and `2312a76` add the Library and game controls. `f31ed0c` verifies that a protected schedule can be edited without revealing or overwriting its original title. [Qt tests](tests/live_audio.cpp) use two local streams and a disposable profile. They check that closing to the background leaves capture running, quitting asks for confirmation, saved playback publishes a generic title and a changed matchup invalidates the reviewed times. The [clip editor](docs/phase5/clip.png) freezes actual samples. Exports are verified before publication and reopened in the helper.

**Dropped connections and desktop startup** · `1ae8417` cuts one real loopback MP3 connection. The first part reports an interruption, one retry fills the remaining window until stopped, both parts decode and saved playback advances across the gap. The other station stays connected. `7d6338f` holds Library events until Qt completes the handshake. A delayed startup test and a native Wayland launch verified the fix.

**Build checks** · All 13 test groups passed on Linux with Qt 6.12.1 and 6.8.3. The 6.8.3 Qt-only build passed seven groups. The staged package rendered the preview, played the offline sample and recorded and reopened a local stream. The original Following, hockey, Radio and compact previews were pixel-identical on the current Qt build. Go vet and the race suite passed.

**Linux endurance verified** · The [eight-hour run](bin/soak-dvr) started December 19, 2026 at 21:21 Eastern with an isolated recorder and disposable library. The recording completed with 28,799.236 seconds of audio, passed page checks and reopened through EOF. Peak resident memory was 20.7 MiB and the maximum live gap was 0.124 s. The helper exited and removed the test library. The run used paced local streams and silent output. A real broadcast and native Windows and macOS runs remain field checks.

**Pass when** an eight-hour listening and recording run finishes without lost audio during normal operation, duplicate jobs, unbounded memory growth or leftover helpers. Separately test forced exit, low disk, disconnects, clock changes and recovery. Report gaps honestly and verify every saved export can be reopened.

## 6 · Move personal data safely

**Try it on Linux** · Open **Settings → Import from Sportray and Yakker** in a fresh live launch. The [Qt preview](docs/phase6/import.png) uses a test profile. Follow the [import and rollback guide](README.md#import-from-sportray-and-yakker) to review, copy and verify before deciding whether to switch. The verified personal copy is active on Linux. The original profile remains available for rollback and both legacy apps are still installed.

**Adapters** · `25af86b` reads both Sportray schemas and Yakker’s desktop preferences, widget settings and custom station list. Only Yakker’s entries are retained from the desktop shell. `af83a6b` reads split and combined DVR indexes without starting a scheduler. Fixture tests cover missing files, conflicting IDs, multipart shows, independent backups, active jobs and a changed source. Go race tests and vet passed on Linux. Manager tests also cross-compiled for Windows x64 and macOS arm64.

- [x] **Preview the import.** `1e8e934` and `f8e7502` show desktop, widget and current app counts, separate score and radio preferences, duplicate and conflicting IDs, missing media and space. The preferred source supplies the first favorites. Other sources add unique entries.
- [x] **Stage a copy.** `9649973` checks both backup manifests, metadata, media and the working copy. A changed source invalidates the review. The app preserves unexpired watches, custom stations, linked parts, clips, bookmarks, resume positions and schedules. Alerts start off and schedules stay paused. Missing audio can be reconnected with **Locate**. Unsupported ticker and alert settings appear as warnings.
- [x] **Verify and repeat.** The [migration test](tests/migration.py) plays both parts of a recovered recording before and after copying, checks independent files, corrupts backups to prove the switch is refused and compares source bytes after rollback. `4543bc5` verifies stable counts on a second import with the first copy active.
- [x] **Rehearse switching and rollback.** `d2e61b6` launches the real Linux app twice on a private desktop bus. The selected profile owns the corresponding DVR, a switch while open is refused, and the imported library survives rollback. Tests use disposable profiles, local audio and silent output.
- [x] **Switch the everyday profile.** On December 19, 2026 the live window and recorder opened against the selected import. Alerts were off at handoff.
- [ ] **Complete the weekly trial.** Stop matching legacy rules and alerts before enabling new ones, then check a full weekly cycle. Keep both apps installed. For rollback, disable new jobs and alerts, switch back and restore any legacy settings you changed. Retire the old apps only after the owner is satisfied.

**Build checks** · All 17 groups passed on Linux with Qt 6.12.1 and 6.8.3. The Qt-only 6.8.3 build passed nine groups. After relocation and removal of the build SDK, the standalone 6.8.3 package located its own helper, staged and verified a test import, played a sample, recorded and reopened a local stream. Go vet and race tests passed. All four original captures matched pixel for pixel on Qt 6.12.1. `e1766cd` waits for the simulated station’s entire reconnect burst before checking Go Live. Native Windows and macOS checks remain open.

## Functional parity review

Compared A Sports App `719f19e` with Yakker `d1449db` and Sportray `546a494` on December 19, 2026. This is a source and workflow review. The proposed order prioritizes missed events and lost recordings. The earlier milestones cover the shared player, scores, game pairing, spoiler protection, DVR and migration. Venue art remains a separate sprint.

### 7A · Keep live games current while browsing

- [x] The [score service](scores/LiveScores.qml) keeps the selected date and live slate in one bounded cache and request queue. A goal while browsing tomorrow triggers one alert, updates the ticker and opens the right game on Today. Historical changes stay silent. Tests cover a midnight rollover and returning from the radio to a protected, paused NHL or MLB game.
- [x] Sportray’s [notification targeting](scores/model/NotificationModel.js) and [close-game rules](scores/model/CloseGamePolicy.js) now cover favorites, watches, overlapping teams, starts, scores, close games, finals and reminders. Each favorite can override all five event types. Reminders use 5, 15, 30 or 60 minutes. Quiet hours, one-hour snooze and early resume persist. Tests cover overlap, protection, overnight quiet hours, suppressed events and restart.
- [x] The [desktop queue](src/alertdelivery.cpp) prioritizes finals, replaces obsolete scores and drops stale alerts. Clicks identify the matchup and day on Linux D-Bus. Qt tray clicks expose only the latest message. The [ticker](ui/SportsTicker.qml) supports edge placement, scrolling, speed and pause controls. Switch between desktop notifications and in-app banners and send a test from [Desktop and alerts](docs/phase7/desktop.png). The [Sportray tab](docs/phase7/review.png) checks the original backup on demand and offers missing settings without activating alerts or replacing edits. New imports merge team rules and start muted.

**Try it on Linux** · Open **Settings → Desktop and alerts → Sportray** to review your active backup. Under **Alerts**, use **Send test** with alerts off. Try [team overrides](docs/phase7/teams.png) and [ticker controls](docs/phase7/ticker-options.png). If you turn on real alerts, disable matching alerts in Sportray first.

**Implementation** · `ade4c25` split the live and visible dates. `9f5b5d7` adapted the Sportray policies. `2524c4a` connected delivery and ticker actions. `f83b8c8` added the controls and import review. A notification can also reopen a date after its cache entry expires. Choosing another screen cancels that pending jump. Shortening a watch after the final keeps its notification valid.

**Verification** · All 17 Linux suites passed on Qt 6.12.1. All four demo captures matched the original images pixel for pixel. Three consecutive live score UI runs passed. A private Linux notification service exercised click routing and cancellation. A headless Sway session confirmed top and bottom anchors with the live binary and isolated profiles. The Qt fallback build passed all nine tests without the audio helper, layer shell or application D-Bus integrations. Native Windows and macOS behavior still needs confirmation on those systems.

### 7B · Make unattended recording dependable

**Recorder core** · Adapted Yakker’s exclusive idle handoff, authenticated local socket, metadata snapshots, capture-only sleep protection and private recording notices. The Go race suite passes on Linux, including job deadlines across handoff, a stalled owner, corrupt indexes, stale previews and preservation of newer clips and bookmarks. Go recorder tests cross-compile for Windows and macOS. The app connects as a client whenever a library has opted in, including while a failed owner is restarting.

- [x] Restore Yakker’s **Keep if busy** close preference alongside Exit and Always use tray. The decision is made at close, including paused playback, local captures and enabled local schedules. Live audio, profile, desktop, live score and Yakker import checks passed on Linux.
- [x] **Optional Linux login recorder.** The [service controller](audio/internal/recording/login_linux.go) registers a private helper with the systemd user manager. The [loopback test](tests/login_recorder.py) ran that binary with an isolated replacement for systemctl. An enabled schedule opened one connection, survived both window clients, rejected disabling during capture, recovered after service failure and returned to local ownership while idle. Profile switching refuses to leave another recorder behind. The unit passed systemd-analyze verification. A failed registration keeps the local recorder. A failed start preserves the login choice until Retry or an explicit switch back. Damaged ownership markers block takeover. Real login and logout remain field checks.
- [x] **[Recorder controls](docs/phase7/recorder.png)** show readiness, storage and connection problems with recovery actions. Linux users can request sleep protection for the duration of each capture and separate notices for starts and outcomes, including missed runs. Notice text always hides titles, stations and scores. Tests cover helper failure, late lock acquisition, release, privacy and avoiding old notices after restart. Sleep protection cannot wake a sleeping computer.
- [x] **[Library backups](docs/phase7/metadata.png)** keep eight verified snapshots in addition to the separate [migration backup](src/migration.cpp). Export to a new file or [preview and confirm a restore](docs/phase7/metadata-preview.png). The recorder rechecks the source, library, audio and upcoming work. It replaces storage settings and schedules, pauses restored schedules and preserves current recordings, clips, edits and bookmarks from a readable index. Recovery leaves audio files alone. A damaged index can only recover backed-up entries.

**Try it on Linux** · Open **Library → Recorder**. Back up now and inspect a preview before trying a restore. To record with the app closed, check for matching Yakker schedules, choose [Start recorder at login](docs/phase7/login-confirm.png) and confirm while idle. Schedule a short show, quit the app, stay signed in and awake, then reopen it and check the capture. Switch to local recording before switching profiles.

**Implementation** · `9342676` added Keep if busy. `700165c` adapted the Yakker recording engine. `68bdc5f` and `4dacc93` connected the login recorder and protected ownership across failures. `17c75ec` added the Qt controls and restore workflow.

**Verification** · All 18 Linux test groups passed on Qt 6.12.1 and all nine passed with audio, desktop D-Bus and LayerShellQt disabled. The full Go race suite and vet passed. The four original demo captures matched pixel for pixel. The expanded login test passed three consecutive runs. In the [longer check](tests/login_recorder.py) with `--after-quit`, the client quit before a real minute boundary. The recorder connected once with no client running, acquired the simulated sleep lock and issued a generic start notice. Reopening, stopping and returning to local mode released the lock, produced one private outcome and left playable audio. The test replaced the desktop tools. A real Linux login, notification delivery, physical sleep protection and native Windows and macOS runs remain field checks.

### 7C · Restore score browsing and game details

**Shared data** · `a5deb4f` added a bounded, atomically replaced schedule cache outside profile preferences. Linux profile tests cover lock contention, reopening and oversized data. The shared score service accepts up to three independent window dates and de-duplicates requests against Today and the main window. An extra window filtered to one league requests only that league on its own date. The offline scores suite verifies pacing, a discarded closed window request, failure counts, shared pauses and the MLB fallback route.

- [x] **Calendar and schedules.** `a4d8bde`, `a71b751` and `6f06695` adapt Sportray’s date, coverage and cache policies. The [calendar](ui/SportsCalendar.qml) and [team or favorites schedule](ui/TeamSchedule.qml) support 35-day paging, merged matchups and return to the selected row. Tests cover all eight leagues, adjacent months, local midnight, partial coverage, malformed caches, cancellations and shared throttling.
- [x] **Details and preferences.** `f4d611c`, `b1d3cf4` and `d3175f4` add validated provider links, team favorites, watches and cached NHL/NBA pregame records and form. The Linux UI suite checks five verified results, protected games, undo and followed-league ordering. `55bb73b` adds provider status for the viewed day and the live slate. Tests simulate a shared host pause and MLB fallback.
- [x] **Score browsing.** Search teams, narrow the league, filter to fresh live games and use the keyboard to move, watch or open a matchup. Sportray’s final result and score change policies exclude uncertain outcomes and stale baselines. Protected rows suppress both cues and disable Live only.
- [x] **Extra score windows.** Open up to three with independent dates, league and team filters. They share one player, polling queue and spoiler policy. The Qt test browses tomorrow independently, checks protection in both windows, opens the right matchup in the main window and closes the extra date subscription. All 18 Linux groups and nine Qt-only groups passed on Qt 6.12.1.

**Baseball navigation** · When a schedule uses an MLB StatsAPI ID and the scoreboard uses ESPN, the app checks both teams and the exact start time. An ambiguous doubleheader leaves the day open. The Qt suite verifies both cases and restores keyboard focus and scroll offset on a 24-game agenda. The combined schedule follows Sportray’s 32-team limit and names the limit when it applies.

**Try it** · In [Scores](docs/phase7/filtered-scores.png), choose [Calendar](docs/phase7/calendar.png) → [Favorites schedule](docs/phase7/favorites-agenda.png). Open a matchup, return to the same row and try a different 35-day range. Open a [second window](docs/phase7/detached.png) with Ctrl+N and filter it to another league. [Pregame details](docs/phase7/pregame.png) use cached data. [Provider status](docs/phase7/providers.png) explains stale data and retry timing. These examples use local fixtures.

**Verification on December 20, 2026** · `50e0414` connected agenda navigation and reversible edits. `f6b3e07` added filters, keyboard controls and independent windows. `e36a557` and `3066243` covered baseball IDs, league-specific requests and agenda position. All 18 Linux test groups passed, as did all nine without audio, desktop D-Bus or LayerShellQt. Five targeted workflows passed at 150% scale. The four original preview images matched pixel for pixel. The live feed check returned fresh data for all eight scoreboards, all six supported standings tables and 17 Bruins schedule entries. Provider failures, fallback, protection and recent form were tested with fixtures. Native macOS and Windows runs remain open.

### 7D · Restore radio and library shortcuts

**Try it on Linux** · Open Radio, stop playback, press Ctrl+E and click the [station name](docs/phase7/compact-stations.png). Search for “Hub Boston”, press Down, F and Enter. The window stays compact and the selection waits for Play. In Library, [trim a recording](docs/phase7/clip.png), export a clip and choose Play original.

- [x] `cad64b2` and `6f36964` restored compact selection, multiword search, keyboard favorites and the stopped queue. The loopback radio check verified zero stream requests until Play, and retuning during playback.
- [x] `90cbccd` and `6f36964` added a [1–240 minute sleep timer](docs/phase7/listening.png) and a 1–720 minute default for new recordings and schedules. Imports recognize Yakker’s desktop duration. Game windows keep the existing three hours and padding.
- [x] `f2ba8f9`, `95a4c5a` and `6f36964` added a zoomable waveform, I/O marks, 50 ms nudges, edge previews and Play original. `2fbadf4` verified the exact sample at 303 ms in a recovered second part after moving and relinking it.
- [x] `b2d2193` and `edf01cb` added a local diagnostics preview and export, capture intervals and estimated gaps between parts. Desktop tests check redaction, owner-only Unix permissions and refusal to overwrite existing files.
- [x] `22adbee` added [F1 shortcut help](docs/phase7/shortcuts.png) and restored Yakker’s playback keys. Checks covered searching without triggering playback, playing a saved selection, pausing, adding a bookmark and opening a recording form without starting a capture.
- [x] `8b691c9`, `9bae897` and `9db0725` added an optional loop with a sample-accurate clock and Yakker’s 30-second initial selection. The two-minute waveform stays available for adjustments.

**Verification on December 20, 2026** · `c2ead09` includes the offscreen captures and live selection checks. All 18 Linux groups passed on Qt 6.12.1, along with all nine Qt-only groups. Three radio and Library workflows passed at 150% scale. The four original demo captures matched pixel for pixel. Go race tests and vet passed. Tests used temporary profiles, local streams, silent audio output and a simulated portal. Physical device, broadcast and native macOS and Windows checks remain open.

### Optional legacy surfaces and release checks

- [ ] Decide separately on full Omarchy popup controls, score bar, station selection, scroll volume, rewind, library, schedules and capture count. The current [companion](integrations/omarchy/README.md) covers show, play/pause and station name. Keep desktop operation independent of the shell.
- [ ] Track Yakker’s terminal player, widget updater, theme choices and Sportray’s interactive fixture replay separately from daily desktop use. Confirm which are needed before declaring literal parity across every legacy surface.
- [ ] Complete the weekly trial and the existing Phase 4–6 hardware, native endurance, packaging and native OS checks. Passing automated tests does not establish those results.

## Artwork coverage

- [x] `fbb52ca` bundles logos for all 269 picker entries in eight leagues. The [source list](docs/artwork/team-sources.tsv) includes extra college opponents. The Qt test decodes each picker mark, distinguishes Chicago teams across sports and checks missing artwork.
- [x] `89b7bda` adds generic football, basketball, baseball and soccer venues alongside the hockey arena. [Full views](docs/artwork/sport-scenes.jpg) and [compact football](docs/artwork/football-compact.png) use synthetic scores. All 17 Linux test groups passed on Qt 6.12.1 and all four original demo captures matched pixel for pixel.

**Phase 8** · Follow the [city and venue artwork sprint](docs/artwork/venue-sprint.md). Start with the largest markets in the station directory. Keep skyline releases independent of venue production.

- [x] **8A · New York pilot** · Compared two Manhattan and two Yankee Stadium candidates in Qt with Boston and Fenway. Chose the Brooklyn Bridge view and the wider frieze for compact legibility. `ca53bd5` matches station cities, venue names and verified MLB IDs. The first two skylines cover 8 of 37 stations.
- [x] **8A · Chicago repeat** · `537adab` and `4b759a3` bundle five new images. [Radio](docs/artwork/phase8-cities.jpg) and Library cover Boston, New York and Chicago, or 10 of 37 stations. `8076235` distinguishes United Center ice and hardwood in [Following](docs/artwork/phase8-venues.jpg) and [compact](docs/artwork/phase8-compact.jpg). See the [prompts and crop notes](docs/artwork/phase8-prompts.md).
- [x] **8A · Linux checks** · `69c3267` shares the active photo with glass panels, caps the sample cache and handles failed loads. `41cef2f` checks scene changes during playback and recording. All 18 Linux groups and all 9 Qt-only groups passed. The scene checks passed three times at 150% scaling. Four original demo captures matched pixel for pixel.
- [x] **8B · Artwork and matching** · Added Griffith Observatory and downtown Los Angeles, plus Tower Bridge and the Shard. `19af75d` carries venue addresses through the score feeds. `bddcc81` matches game sites and station cities independently across five markets. The three signature venues stay in place.
- [x] **8B · Integration** · `296f415` adds [Los Angeles and London](docs/artwork/phase8b-radio.jpg) and sport fallbacks for missing skylines. `438acc6` checks all 16 covered stations out of 37 (43%), a custom Portland station, and location changes behind hidden scores. `ffb3fd1` covers London districts and Anaheim. All 18 Linux groups, 9 Qt-only groups and the 150% scene checks passed. Four demo images matched pixel for pixel. See [Following](docs/artwork/phase8b-games.jpg), [compact](docs/artwork/phase8b-compact.jpg) and [review notes](docs/artwork/phase8b-prompts.md).
- [x] **Skyline batch 2** · Added Dallas–Fort Worth, Toronto, Atlanta and Philadelphia. `33ee716` checks six more stations and four matchups in Qt. `ceae4e3` maps verified venues, including suburban sites. Chose the Toronto framing that keeps the CN Tower clear of the visiting team logo. Nine markets cover 22 of 37 stations (59%).
- [x] **Batch 2 · Linux verification** · `2ee246b` bundles [Radio](docs/artwork/batch2-radio.jpg), [Following](docs/artwork/batch2-games.jpg) and [compact](docs/artwork/batch2-compact.jpg) scenery. `4468299` cycles nine cities twice during playback and recording, including glass cache eviction. All 18 test groups, 9 Qt-only groups and the 150% checks passed. The executable grew by 10.05 MiB. See [prompts, site references and memory measurements](docs/artwork/batch2-prompts.md).
- [x] **Skyline batch 3** · Added Montréal, Detroit, Seattle and Minneapolis. `6943f75` checks seven stations and four games in Qt. `06f699b` matches station and game locations, including St. Paul, Minnesota in the Minneapolis market. The higher Stone Arch Bridge framing keeps the arches above the game list. Thirteen markets cover 29 of 37 stations (78%).
- [x] **Batch 3 · Linux verification** · `5f6d34c` bundles the skylines shown in [Radio](docs/artwork/batch3-radio.jpg), [Following](docs/artwork/batch3-games.jpg) and [compact](docs/artwork/batch3-compact.jpg). `6bc1fcd` cycles 13 cities twice while playing and recording. All 18 test groups, 9 Qt-only groups and the 150% checks passed. The four demo captures matched pixel for pixel. The executable grew by 9.88 MiB. See [prompts, location sources and memory measurements](docs/artwork/batch3-prompts.md).
- [x] **Skyline batch 4** · Added San Diego, Denver and Pittsburgh. `90595b8` checks five more stations and three games. `501576e` matches game sites, including La Jolla, Commerce City and Boulder. Chose a river-level view to keep Pittsburgh’s yellow bridge above the player. Sixteen markets cover 34 of 37 stations (92%).
- [x] **Batch 4 · Linux verification** · `00cc17e` bundles the [Radio](docs/artwork/batch4-radio.jpg), [Following](docs/artwork/batch4-games.jpg) and [compact](docs/artwork/batch4-compact.jpg) artwork. `040f806` exercises 16 cities twice during playback and recording. All 18 Linux groups, 9 Qt-only groups and the 150% checks passed. Four demo images matched pixel for pixel. The executable grew by 7.28 MiB. See [prompts, location references and memory measurements](docs/artwork/batch4-prompts.md).
- [x] **Skyline batch 5** · Columbus, Cleveland and Dublin complete all 37 bundled stations in 19 markets. `58bee7a` checks the Qt Radio and Library test cases against the station directory. `a43b25b` matches venues and distinguishes Dublin, Ireland from Dublin, Ohio. The second Columbus view keeps LeVeque Tower clear of the Blue Jackets logo.
- [x] **Batch 5 · Linux verification** · `33abded` adds [Radio](docs/artwork/batch5-radio.jpg), [Following](docs/artwork/batch5-games.jpg) and [compact](docs/artwork/batch5-compact.jpg) scenery. `13ec9a4` cycles all [19 markets](docs/artwork/station-skylines.jpg) twice while playing and recording. All 18 Linux groups, 9 Qt-only groups and 150% checks passed. Four demos matched pixel for pixel. The executable grew by 7.02 MiB. See [prompts, sources and measurements](docs/artwork/batch5-prompts.md).
- [ ] **8C** · Decide which venues merit their own art. SoFi and Emirates remain candidates for football and soccer. Keep generic sport scenes for uncertain locations and test all eight leagues.
- [x] **8D · Build and package checks** · Pack the original art locally with Qt at build time. Keep Boston, Fenway and the hockey arena as PNG references. Check lossless team marks against their original rendered pixels. `246a192` decodes every installed scene and its glass sample. `aa7f23c` measures switching and memory over repeated passes.
- [x] **8D · Linux measurements** · `e113fdf` keeps all art offline and `9daa7c9` measures installed startup and scene loading. The selected Qt 6.12.1 build reduced the archive from 176.0 to 113.3 MiB. Median scene readiness fell from 28 to 17 ms. Verified 2,800 rapid switches and 196 animated switches. See [package measurements](docs/artwork/phase8d.md) and [Qt comparisons](docs/artwork/phase8d-comparison.png).
- [ ] **8D · Native follow-up** · Repeat the installed checks on Windows and macOS, and monitor GPU memory and frame delivery during a multi-hour desktop session.
- [x] **Background treatments** · `712d736` makes Soft dusk the default at 45% saturation and 72% opacity over navy. [Settings → Background](docs/artwork/background-picker.png) switches between six treatments while audio continues. Each profile remembers its selection. The same treatment applies to scenery and glass in the main window, compact player and detached scores. Linux checks covered 150% scaling and three passes through all 28 scenes with motion off. Median scene readiness was 21–22 ms per pass in the local Qt 6.12.1 build.

## 9A · Review the player, games and scenery together

- [x] `7f18218` gives the five desktop tabs common margins and consistent gaps. Following, Scores, Standings and Library reserve the same space for playback. Radio keeps its larger player and shows whole station rows.
- [x] `baae7ca` gives short slates more room for the scene, keeps the paired teams visible during playback and separates matchup actions from statistics. Compact mode fits longer team codes and scores. The information dialogs share a darker backdrop and clearer headings.
- [x] Linux Qt 6.12.1 passed all 18 test groups. The prototype suite also passed at 150% scale. Checked the player and card bounds at 760 × 560, 1400 × 1120, 1280 × 720 and 800 × 960. Captured all 19 radio markets, four dedicated venues or configurations and five sport backgrounds using test data.
- [ ] **Personal review.** Compare a [short Fenway slate](docs/phase9a/fenway.png) with a busy day. Pause a paired game, move from [Following](docs/phase9a/nhl-protected.png) to [Scores](docs/phase9a/nhl-scores.png) and open [game details](docs/phase9a/details.png). Check whether the player, game actions and station shortcuts feel distinct. Compare [Radio](docs/phase9a/mlb-radio.png) with [compact mode](docs/phase9a/mlb-compact.png) on your usual display. These captures use fixtures.

## 9B · Refine the everyday screens

- [x] Audited 170 Linux fixture captures across 36 topics at `97d8da3`. Keep the city artwork, Soft dusk, centered venue information and conditional player. Compare the same fixtures as each change lands.
- [x] `526fe5b` reflows live pages at 760 × 560, groups settings in one index and keeps scene controls out of the player. The narrowest dock keeps mute and output selection. Use Radio for the slider. `9bf30e1` gives import a numbered, expandable list with no 100-item cutoff and a separate profile confirmation.
- [x] `01ea356` collapses the duplicate game on short slates, consolidates the Scores toolbar, pins standings labels and shows seven dates at a time in team and favorites schedules. A quiet day offers Next day. Detached Scores remembers its height for the session.
- [x] `2c5c176` names saved audio, live destinations and active recording jobs across Radio, the dock and compact mode. Stop playback is separate from the job in Library. Idle Radio shows more stations.
- [x] `34ed699` gives the dock transport controls, puts recording settings together and places both game times beside the decision. Recording review includes padding, time zone and estimated space.
- [x] Linux Qt 6.12.1 Release passed all 18 groups and the prototype passed at 150% scale. Confirmed both moved-game choices, an import list with 120 entries, a saved 98.5 show with WEEI selected and keyboard navigation at the desktop minimum. Captured 41 comparisons and retained [seven before-and-after pairs](docs/phase9b/README.md) in the repository.
- [x] Desktop review led to `dd07a74`. The [revised header](docs/phase9b/README.md#navigation-follow-up) highlights the current page and centers the sports and audio groups in their respective halves with open space between them. The heart in the right toolbar opens Manage teams and leagues. Navigation tests check alignment and interaction at 760 × 560, 1100 × 734 and 1440 × 900 at standard and 150% scale. Real listening and device checks continue under 9C and 10.

## 9C · Performance and reliability

The Linux checks ran independently of 9A personal review. See the [measurements and repeatable checks](docs/phase9c.md).

- [x] `af91595` shares pending score requests across calendar and scoreboard views, honors manual refresh and ages borrowed results. The isolated Linux suite passed 292 score checks and eight provider gate checks, including offline backoff and recovery.
- [x] `0f2c594` rebuilds the startup buffer after underruns, avoids repeated rewind encoding during jitter and keeps unrelated connections open on a retune. The radio race tests and a full rewind buffer soak passed.
- [x] `7d853ae` lets adjacent shows and linked retries wait for a stopping recording to release its slot. Empty failures retain their error without leaving an empty capture. The regression cases passed five repeated race runs.
- [x] `3070ccf` adds a repeatable radio benchmark. `5899c6c` separates playback progress from station changes and suspends hidden waveform work. Median Qt process CPU fell from 2.05% to 0.53% of one core while hidden and from 5.25% to 4.55% on Radio. Compact playback was essentially unchanged.
- [x] All 18 Linux test groups passed, including desktop controls while hidden. Verified 560 scene changes, four identical demo captures and three minutes of simultaneous playback and recording through automatic finish and replay.
- [ ] **Field check.** Listen through a full game on the normal desktop, hide and restore the window, switch outputs and check sleep recovery. Compare a real recording with the local checks. Repeat on native Windows and macOS builds.

## 9D · Release and data protection

- [x] `45eaaa6` refuses to overwrite a profile restored, replaced or removed during a session. Isolated tests exercise an abandoned write, malformed data, future versions, links and valid older preferences.
- [x] `6f87ae7` adds native architecture checks, explicit Mac helper signing and Unicode staging paths to the [desktop workflow](.github/workflows/desktop.yml). The workflow passed lint. The recorder tests cross-compiled without cgo for Windows x64 and both Mac architectures. Native builds and devices remain open.
- [x] [Package checks](bin/check-package) exercised a Phase 8D installation and the new Qt 6.12.1 candidate with temporary profiles. The previous app selected the import. The new app kept favorite teams and stations, recovered a truncated recording index, reconnected a moved file, played both parts and rolled back. Source data and backups matched byte for byte.
- [x] `470f8d1` exercises protected scores, retuning, recorder growth and replay through a listener outage. Hockey and baseball passed three consecutive runs each. The recorder connection stays up during the simulated listener and score outages.
- [x] `f14d8ce` verifies the relocated Linux x86-64 archive (113.3 MiB) against the prior 8D package. Its checksum, bundled Qt library resolution, 28 backgrounds, silent playback, restore and rollback checks passed from a Unicode path. All 18 Release groups passed. The archive is for local testing. Native Windows and Mac playback, distribution signing and physical device checks remain open.

## 9E · Maintainability

- [x] `79fa812` scopes QML deployment to production views. The Linux package check rejects accidental Qt Test and Quickshell modules. The benchmark uses the build kit's matching Qt Test library. The extracted Qt 6.12.1 app passed four cycles through all 28 scenes.
- [x] `77c7e86` strips the HTTP Referer on station redirects so the next server cannot receive a private URL through that header. A local redirect test reproduced the issue before the fix. `8c831b0` shares a bounded client across recorder checks, limits reader stalls and avoids printing full libraries in failures.
- [x] `2e4c2e0` keeps imported and live data within the same profile and station limits. `dced83d` shares visible-control lookup, registers Frost once and gives the application window a name that covers all three modes. Retain the demo and sample paths for offline checks. The existing prototype test name and the original Sportray profile path remain compatible.
- [x] `62e703f` supplies missing dialog colors in two test windows. All 18 Linux groups passed on both Qt 6.8.3 and 6.12.1. The nine Qt-only groups and the 150% demo check passed. Following, hockey, Radio and compact demo captures matched 9C byte for byte.
- [x] `5b06208` adds [Linux archive creation and developer notes](README.md#make-a-linux-test-archive). Two packages from the same Qt 6.12.1 build were byte-identical. The installation shrank from 204.9 to 194.3 MiB and the archive from 113.3 to 110.5 MiB. Both Qt kits passed installed checks. The final archive also passed the 8D upgrade rehearsal and separate live launches with a private desktop bus, disposable profiles and silent output.

## 10A · Speaker selection

**Try it on Linux.** Connect a speaker in the desktop’s sound settings. While listening, open the headphones beside volume, choose the speaker and close the picker. Pause, rewind and switch to compact mode. Choose **System default** from the same control and resume. The choice lasts for this audio session.

- [x] `2aed536`, `55f854f` and `5104422` add native audio discovery, an optional output snapshot on the private helper connection and a keyboard-accessible picker beside volume. The silent device, protocol and isolated keyboard tests passed on Linux.
- [x] `6f6ac25` separates output changes from tuning. The supervisor retries a stopped output and tries the previous route if a new device fails to open. Focused Go race tests passed three consecutive runs. Go vet passed.
- [x] `302ca6e` exercises the full, bottom bar and compact controls. Linux hockey and baseball fixtures switched while recording and again during paused rewind. The same station connections, recording, cursor and spoiler protection survived. Saved playback and the sample loop passed. All 18 Qt 6.12.1 Release groups passed. The four demo captures matched 9E byte for byte.
- [x] `a115825` adds a [private Linux audio test](tests/output_linux.py). Three runs verified actual stream destinations on two virtual PipeWire outputs, unchanged desktop default, stale-device rollback and return to System default with a single loopback station connection. A separate desktop scan listed an output without starting playback.
- [ ] Listen on physical speakers and a connected Bluetooth device, disconnect and reconnect it, then try System default. Repeat on Windows and macOS.

## 10B · Google Cast

- [x] `f18528f` discovered two distinct receivers on the Linux LAN in both checks. Discovery did not connect to them or start playback.
- [x] `5d9bfbe` adds a [Cast sender and local relay](audio/README.md#google-cast). The loopback TLS receiver checks launch, heartbeats, rejection, takeover, cancellation, targeted stop and HTTP access restrictions. The helper keeps receiver addresses out of the UI and profile.
- [x] `fec2694` and `7eae2ab` send the shared player output as paced stereo Opus. The decoder read the resulting stream. Race tests exercised launch failure, remote stop, a game with independent recording and paused rewind, saved playback and a return to local speakers.
- [x] `8d883cf` adds **Find Cast devices** beside **Refresh** in the output picker. A temporary live profile displayed two receivers at full and compact sizes without launching either. Short-lived station pickers stopped preloading offscreen rows after a teardown warning. Three consecutive hockey and baseball replay pairs passed.
- [x] `50dadb7` adds macOS local network metadata and a packaging check. Workflow lint passed. The Cast transport tests cross-compiled for Windows x64 and both Mac architectures.
- [x] `ac8df59` marks the picker busy as soon as a refresh starts. Five sample runs and a fresh two-receiver discovery check passed. All 18 Linux Qt 6.12.1 Release test groups passed, and the four demo views matched 10A byte for byte.
- [ ] Listen on a physical Nest speaker and a Cast-enabled Sony TV, then check Windows and macOS.

## 10C · Sonos

- [x] `c41952a` shares the receiver-restricted relay with Cast. `93fb5b0` adds a paced 48 kHz stereo MP3 stream at 128 kb/s for Sonos. A separate decoder checked stereo channels and silence after mute.
- [x] `ad59a28` checks the relay request and transport state before confirming playback. Simulated speakers exercised rejection, takeover and targeted cleanup.
- [x] `d4d030f`, `c5ea419` and `db8bf92` add **Find Sonos** and parallel SSDP and Bonjour discovery. SSDP alone missed this network. Both speakers reported one visible coordinator. The Linux full and compact pickers showed one Sonos destination and still found both Cast receivers.
- [x] `269fc04` routes the shared player to Sonos. Two runs with Go’s race detector covered live rewind, saved playback, independent recording jobs and handoff back to local audio.
- [x] `79fbc19` checks receiver ownership, failed starts and local handoff with simulated speakers. The app rechecks the coordinator and visible group membership before changing the source. The read-only check passed on Linux. The picker reminds listeners to check room volume before starting.
- [x] `4bdced2` uses one predictable LAN relay port, TCP 24783, for Cast and Sonos. The helper requires the selected receiver’s address and a fresh per-session URL. After a blocked connection, the picker suggests checking that port. A source-specific firewall rule allowed the soundbar’s request through.
- [x] `f0eae7a` handles the short MP3 probe before the [Sonos radio stream](audio/README.md#sonos). A soundbar paired with a subwoofer fetched digital silence, reported PLAYING and returned to STOPPED. The final check used the production transport. Three race-test runs covered both GET patterns and verified that the probe decodes to silence.
- [x] `b0f24b4` keeps the venue and TV listing centered above the team names on Following. The Pacers–Lakers fixture checks the complete listing and clearance at 920 × 800 and 760 × 560.
- [x] All 18 Linux Qt 6.12.1 Release test groups passed with the layout and Sonos changes. Go vet, module verification and workflow lint passed. The Sonos transport tests cross-compiled for Windows x64 and Intel and Apple silicon Macs.
- [ ] Listen to a live station and a saved recording on Sonos, check the delay and return to local audio. Test on native Windows and macOS builds.

## 10D · AirPlay

- [x] `9bea10e`, `f6f4b02` and `c9cf334` browse Bonjour for AirPlay audio receivers on demand and declare the service in the Mac bundle. Both Linux picker sizes found one receiver using a temporary profile. Discovery opened no playback or pairing session.
- [x] `efd4919` adds **Find AirPlay**, the active output icon and masked four-digit code entry in full and compact views. Simulated input covered cancellation, invalid IDs and leading zeros.
- [x] `a77f043` and `091b706` send stereo audio through an optional, isolated pyatv runtime. A local AirPlay v1 receiver verified the actual audio samples, the absence of receiver volume commands and session teardown.
- [x] `2e24d12` keeps the previous output during verification, limits credentials to this helper session, and routes live, buffered and saved audio. Three focused race-test runs covered output loss, fallback, rewind and an independent recording.
- [x] `acef440` checks a real sender's PIN request, cancellation, rejected code and unsupported access modes against a local simulator. A fresh [optional installation](audio/README.md#airplay) passed the loopback and discovery tests with the Go race detector. All 18 Linux Qt 6.12.1 Release groups, Go vet, module verification and workflow lint passed. AirPlay tests cross-compiled for Windows x64 and Intel and Apple silicon Macs.
- [ ] With a receiver in sight, check a real four-digit code and low-volume playback on a compatible TV or Roku. Check return to System default and repeated connections. Verify Apple TV and native Windows and macOS builds when available.

## 10E · Remembered outputs, reconnection and live radio delay

- [x] `ea2f863` validates up to 12 saved output shortcuts and per-output delay settings. The profile contains a display name, opaque ID, delay and optional indication of an AirPlay pairing. Each session starts on System default.
- [x] `bd20d24` and `ce79c96` add delay on the live playback clock and test changes during playback, pause, seek, Go Live and a failed speaker switch. Delay ranges from 0 to 30 seconds in 0.1-second steps.
- [x] `df3e1c8` and `e145032` add optional AirPlay credential storage through Linux Secret Service, macOS Keychain or Windows Credential Manager. Saving, restoring and forgetting use the helper's private connection. A simulated vault covers unavailable storage and deletion while the receiver is offline.
- [x] `461c69c` adds Settings, Remember, Reconnect and Forget in both picker sizes.
- [x] `3ee284e` applies the new route's delay from the first output callback and restores the previous delay on rollback. `fd308c9` connects both pickers to fresh discovery, remembered delays and the keyring. Tests cover a silent restart on System default, failed discovery with a cached row, offline deletion, retry after denied access and reconnecting a paired receiver.
- [x] `74517bd` verifies a live delay change, pause, switch, failed switch and return to default with a single station connection on [two virtual PipeWire outputs](tests/output_linux.py). The [Linux Secret Service check](tests/airplay_keyring_linux.py) saved, reloaded and deleted a test credential in a disposable GNOME keyring.
- [x] `917664e` checks that adding delay hides a linked baseball score while the independent recording continues. Resetting delay keeps the score protected. All 18 Linux Qt 6.12.1 Release groups passed. All seven Go packages passed the race detector. Go vet, module verification and workflow lint passed. The AirPlay tests cross-compiled for Windows x64 and both Mac architectures. Following, hockey, Radio and compact demo captures matched a fresh build of `036abf9` byte for byte.
- [ ] Check a physical speaker against a TV broadcast, including reconnect and return to System default. Verify real keyring prompts, pairing reuse and deletion on Linux, Windows and macOS.

## Following and game radio

- [x] `d9c08ee` gives Following's list area to games and keeps favorite stations in Radio. Following, Scores, Standings and Library share a bottom player while listening, paused, reconnecting or recording. A recording by itself links to Library.
- [x] `529bec7` separates typed ESPN radio listings from television and checks the daily MLB broadcast schedule for featured games. A match requires both teams and the start time.
- [x] `8aeed5a` offers **Listen** for a single station or a short feed list with home and away labels. It uses available stations, saved choices, game listings and [researched fallbacks](docs/radio-coverage.md) covering 40 team and sport combinations plus selected Premier League slots. **Details → Radio** keeps manual pairing available.
- [x] All 18 Linux Qt 6.12.1 Release groups passed. Fixtures covered a tall eight-game slate, idle and recording-only layouts, direct tuning, two feeds, unavailable stations, conflicting schedules, doubleheaders and spoiler protection. Audio tests used local streams and silent output.
- [ ] Check actual online play-by-play during a game in each market. Record alternate stations and streaming restrictions as they turn up. Revisit team assignments when rights change.

## 11A · Functional parity audit

The [comparison and remaining gaps](docs/phase11a/README.md) cover listening, sports, recordings, desktop controls and migration. The combined build is ready for a weekly trial. Keep both legacy apps available through 11D. Physical playback and native release checks remain open.

- [x] Use A Sports App `08f145f`, Yakker `d1449db` and Sportray `546a494` as the comparison baseline. Inspect the sibling checkouts without changing their files, profiles or running services.
- [x] [Sports review](docs/phase11a/sports.md) · Recent results require a final, overnight live games stay visible and saved teams can be reordered or removed without a loaded scoreboard. Four targeted Qt cases passed on Linux.
- [x] [Radio](docs/phase11a/radio.md) and [recording review](docs/phase11a/recordings.md) · Restored favorite-first station search, combined filters and guidance for missed shows. The isolated Linux live audio suite passed with loopback streams.
- [x] Keep the previous listening volume through a muted restart or Yakker import. A failed favorite write leaves the heart unchanged, and a failed station-file removal keeps playback running. Tested with temporary profiles.
- [x] Restore 1.75× playback, timestamp names for blank bookmarks and protection against accidental station changes from desktop controls in the clip editor. Verified in the Linux DVR fixture.
- [x] Trace desktop playback and import behavior. Linux MPRIS now publishes the saved playback rate and assigns a separate opaque ID to each new source. Private D-Bus tests verified stale and current seek commands while keeping the title redacted.
- [x] Exercise the fixes with local streams, synthetic games, temporary profiles and a private Linux session bus. The new [bookmark form checks](scores/tests/tst_RecordForms.qml) cover named and timestamped bookmarks and require a nonempty rename.
- [x] Rank remaining gaps, record intentional differences and assign real-world checks to 11B–11E. Keep shell-specific controls optional.

**Verification on December 21, 2026** · All 18 Linux Release groups passed together on Qt 6.12.1 after `26a4e82`. The score suite passed 303 cases. Five targeted workflows passed at 150% scale. The detached window test passed eight consecutive runs after waiting for the treatment buttons to finish layout. Public stations, physical receivers, a full game and native Windows and macOS sessions remain unverified in this pass.

### Follow-ups from the comparison

- [x] **11B · Game radio.** Show the source for each suggested station and keep manual pairing available. A silent live check found strong evidence of play-by-play for Columbus at Philadelphia on WBNS-FM.
- [x] **11C · Recovery.** Verified show-level resume, capture windows, a missing middle file, two recorder crashes and independent stream outages on Linux.
- [ ] **11D · Daily use.** Include the 9A personal review and 9C and 10A–E field checks in the weekly trial. Decide whether to restore Following filters, direct agenda details, clip re-editing, combined bookmarks and extra station fields.
- [ ] **11E · Release.** Check native media controls, devices, background behavior, packaged upgrades and rollback on each target. Keep the optional Omarchy companion separate.

## 11B · Game radio

The goal is to tell a listener which team a station covers and why it appears. A published radio assignment is evidence for the broadcast. Only a listening check can establish what the online stream carries in a given market.

- [x] Compare the existing matcher with the [June 19 MLB schedule](https://statsapi.mlb.com/api/v1/schedule?sportId=1&date=2026-06-19&hydrate=team,linescore,broadcasts). Seattle and Los Angeles had usable stations missing from the results. The original matcher returned only one station per side.
- [x] Separate saved preferences, game listings, team defaults and inferred time slots. Resolve alternate feeds and suppress conflicting defaults without losing manual choices.
- [x] Check provider type, market, date and freshness boundaries. All 33 LiveScores checks passed in an isolated Qt build. Typed ESPN markets use fixtures. MLB national simulcasts were checked against a real World Series listing.
- [x] Verify real labels against the bundled catalog and app code. [Three MLB dates](docs/phase11b/evidence.md) matched 23 of 60 listed sides. The [NHL schedule check](docs/phase11b/evidence.md#reviewed-nhl-schedules) covers 75 games. Twenty Columbus and Rangers assignments move off the usual station.
- [x] Show the evidence for Listen in Following and Details, including unavailable assignments and streaming limitations. Preserve one-click listening, manual pairing and score protection.
- [x] Refresh visible MLB listings on their own deadline, including protected games. Unknown station names keep shared flagships out of inferred results. A saved game choice stays in place with a warning if the listed team moved to an alternate.
- [x] Compare published listings with actual internet broadcasts during play. [Field notes](docs/phase11b/evidence.md#in-game-checks-on-december-21-2026) distinguish local speech recognition from station matching. The test used this connection without collecting location or playing through speakers. Regional limits can vary elsewhere.

**Verification on December 21, 2026** · All 18 Linux Release groups passed together on Qt 6.12.1 at `3d87d3e`, including 310 score tests. The three radio UI workflows also passed at 150% scaling. [Small-window picker](docs/phase11b/listen.png) · [Sources and field checks](docs/phase11b/evidence.md)

## 11C · Recording recovery and endurance

Follow [the Yakker comparison](docs/phase11a/recordings.md) through the full Library workflow. A show is one scheduled occurrence, including any recovered parts. Its title alone is never a grouping key.

- [x] Derive a show resume target using the last listening position, skip unavailable parts and offer a replay after completion. Preserve per-file playback and bookmarks.
- [x] Group parts in Library, keep search and keyboard controls working, and provide Previous and Next navigation to each file.
- [x] Show the scheduled program, padded capture window and observed capture timestamps. Keep unknown ends explicit and respect spoiler protection.
- [x] Interrupt a scheduled capture twice, reopen the Library with a missing middle file and verify progress, recovery and replay with the real decoder.
- [x] Exercise network loss during simultaneous recording and listening. Check reconnection, bounded history, capture integrity and saved playback under silent output.
- [x] Run the Linux Release suite and check the [recovered show](docs/phase11c/recovered-show.png) and [missing file at 760 × 560](docs/phase11c/missing-part.png) at 100% and 150% scaling.

**Linux results · December 21, 2026**

| Check | Observed result |
| --- | --- |
| [Recorder and Library](tests/recorder_recovery.py) | Three files under one airing. The first file stayed byte-for-byte intact. After Part 2 went missing, its bookmark remained and the Qt client resumed Part 3, paused, continued and offered replay from Part 1. |
| [Ten-minute loopback test](audio/README.md#offline-tests) | The live stream dropped at 3 seconds and the recording source at 9 seconds. Each reconnected once. The two linked files passed page and playback checks through the end. They held 596.756 seconds, a shortfall of 3.244 seconds including reconnect time and encoder boundaries. Peak helper RSS was 21.2 MiB. |
| Rewind and saved playback | The accelerated test fed 21,693.84 seconds of synthetic stereo through 12 wraps. Disk use stayed at 28,917,760 bytes. The separate 12-hour seek fixture passed. |
| Regression checks | All 19 Linux Release test groups passed with scratch space on the build drive. Targeted Go race checks passed twice. The recording forms passed in three time zones. |

These checks used isolated libraries and silent output. The [earlier eight-hour run](#5--bring-back-the-dvr) covered uninterrupted recording. Real desktop sleep, login, speakers and native packages remain in 11D–E.

## 11D · Daily use and real-world qualification

Keep Yakker and Sportray installed through the trial. A rehearsal can expose problems early. Count the week from the first day of normal use with the chosen alert and recording settings.

- [x] Check the selected import, rollback selection, both legacy schedulers and both legacy alert profiles before enabling anything. On December 21 the Linux desktop reported a running user service manager, notification service, portal and tray watcher.
- [x] Run [three simulated Sunday broadcasts](audio/internal/recording/weekly_test.go) across the New York fall clock change. Each started once and stopped on time. Reopening during the repeated hour preserved history and the next local start. Ten runs under the Go race detector passed.
- [x] Verify [unattended network capture](audio/README.md#optional-linux-field-check) in a temporary systemd user service. After exit and reopen, check the recording, next weekly date, saved position and playback through the end. The check leaves the installed recorder and personal settings alone.
- [x] Rehearse hidden alerts, opening the game from a notification and suppression across restarts. Over 128 muted transitions could evict a recent start or final and allow a duplicate. Reserve up to 32 existing slots for the newest starts and finals. Keep the seven-day expiry and retain the latest timestamp when merging duplicates.
- [x] Rehearse hockey and baseball from Following through compact mode, a hidden window, protected score updates, recording, an outage, saved replay and a return to the selected live station. All 19 Linux Release test groups passed together.
- [x] Check the live executable on a private Linux desktop bus with a temporary subset of imported preferences. The selected station responded to play, pause, resume and stop. Restart stayed stopped. Private PipeWire routing, delay and device loss passed, as did save, reload and removal in a disposable AirPlay keyring.
- [ ] Follow a full game on the usual desktop. Check the 9A layout, compact recording indicator, background controls, live audio, saved replay and the return to live.
- [ ] Confirm a real alert and a weekly show across seven days on the chosen profile. Check login, sleep recovery outside an active capture and duplicate legacy activity.
- [ ] Check physical audio outputs, TV delay and AirPlay pairing in sight of the device. Review optional legacy controls before deciding whether to retire either app.

### Unattended recordings · December 21, 2026

The first WBNS run saved 58.552 seconds of a one-minute window and reported a partial recording. The next checks allowed ten seconds before the scheduled minute and five seconds after it. The client exited before capture began. Times below are recorder observations, not a measurement of program content.

| Station | Saved audio | Start relative to show | End relative to show | Result |
| --- | ---: | ---: | ---: | --- |
| WBNS-FM · Columbus | 73.336 s | 7.373 s early | 5.001 s late | Partial pre-roll, resumed after reopening |
| WBZ-FM · Boston | 73.493 s | 8.554 s early | 5.001 s late | Complete, resumed after reopening |

The Library now explains whether a delayed connection used up early padding or missed the scheduled start. It preserves the recorder's partial status and unrelated warnings. Checked the timing messages, hidden alerts and both game workflows at 150% scaling.

## 11E · Cross-platform release

[Candidate guide and measurements](docs/phase11e/README.md) · The 0.1.0 Linux AppImage is 107.6 MiB. Median Radio startup was 172 ms extracted and 362 ms with extraction on every launch. All 20 Linux Release groups passed with Qt 6.12.1 including the new package checks. Tests used temporary profiles, recordings and service fixtures. The 11D installation stays in use.

- [x] **11E.1 · Linux candidate.** Built the versioned x86-64 AppImage with the app, audio helper, Qt, artwork and launcher. Checked the extracted payload and the single-file extraction fallback. A mounted FUSE launch remains a field check. [AirPlay setup](audio/README.md#airplay) stays optional.
- [x] **11E.2 · Native package preparation.** The desktop workflow now creates versioned Windows x64 and separate Intel and Apple Silicon ZIPs, checks the extracted payloads from a Unicode path and retains verified packages with SHA-256 checksums in private repositories. Workflow lint, local archive fixtures, Windows resource compilation and recorder test cross-compiles passed. Native runner results are still required.
- [x] **11E.3 · Linux upgrade and rollback.** Verified the 9E archive against the extracted AppImage. A weekday rule, recordings, progress, bookmarks, clips, alerts and remembered output delays survived the relevant handoffs. Tested busy-owner protection, idle helper replacement and reconnect with a private service manager. A newly staged profile keeps alerts off. The 9E app needs the original compatible profile for rollback because it predates saved speaker settings.
- [x] **11E.4 · Distribution review.** [Decision and open release requirements](docs/phase11e/distribution.md#release-decision) recorded. Keep 0.1.0 private.
  - [x] Documented [signing, notarization and one manual update path](docs/phase11e/distribution.md). CI retains test packages only in private repositories. Public signing and publication are separate owner decisions.
  - [x] [Media and data review](docs/phase11e/media.md) counted 956 team marks, 37 station marks and 28 scenes. The Linux release job now checks and hashes the resource inputs. Public clearance for the 993 marks is undocumented. Keep all artwork in the private build.
  - [x] [Audio review](docs/phase11e/audio.md) verified ten Go dependencies on four targets plus both codec trees. Added miniaudio and codec credits and exercised a modified Shine encoder in an isolated Linux helper. The Linux release job repeats both checks.
  - [x] Built the [private audio source kit](docs/phase11e/audio-source.md) twice with identical hashes. From empty caches the extracted ZIP rebuilt both native codecs, relinked the helper, passed playback and encoder checks and rejected a modified module archive.
  - [x] [Runtime review](docs/phase11e/runtime.md) matched all 142 deployed Qt, QML and ICU files to the SDK. The updated AppImage adds 14 notice files. A fresh extraction matched all 220 inventory entries and the Linux tarball passed separately. Each desktop packager now records file hashes, link targets, versions and the archive digest.
- [ ] **11E.5 · Native qualification.** Collect runner results and exercise native playback, desktop controls, notifications and device changes on the target systems.
  - [x] Check architecture and dependencies across Windows DLLs and executables and Mac frameworks, plugins and helpers. A locked extraction blocks delivery. Local archive fixtures passed. Native runner evidence is pending.
  - [x] [Linux virtual audio](docs/phase11e/linux-audio.md) passed three runs on the extracted helper. Both private outputs received audio, switching preserved the default and an unavailable device recovered to the working output.
  - [x] [Linux media controls and notifications](docs/phase11e/linux-desktop.md) passed three private D-Bus runs against the extracted app. The unmodified player served MPRIS. A test-only Qt plugin supplied the offline score changes and a simulated notification daemon confirmed action routing and banner fallback.
  - [x] [Linux window checks](docs/phase11e/linux-windowing.md) ran on private Sway displays using Qt Wayland and XCB via Xwayland. Tiled, floating and compact rendering and tray-absent close passed. Wayland restored with size drift. The Xwayland keyboard transition still needs checking.
  - [ ] Collect Windows x64, Intel Mac and Apple Silicon runner results and native upgrade checks. Record physical output and keyboard behavior, tray or menu bar interaction, notification activation, sleep and resume and real-device changes separately for each OS.
  - [ ] Keep local evaluation notes and the roadmap outside the tracked source tree after this checkpoint. The earlier project history retains them.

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

Run the native desktop workflow when a remote runner is available. Check the Windows and both Mac ZIPs against earlier builds on their respective hosts. Keep the [11E.4 release requirements](docs/phase11e/distribution.md#release-decision) open until cleared. No public release is planned for this candidate. Leave the weekly trial running on its existing installation.

Continue 11D with the [weekly trial](docs/phase11a/README.md#what-still-matters-in-order) on the imported profile. Choose one alert owner and one recurring broadcast. Disable only overlapping legacy jobs and alerts before turning on the replacements. Keep the app open for local schedules or opt into the Linux login recorder. Confirm an alert opens the right matchup, compare scheduled and actual recording times, resume after reopening and verify the next airing. Test sleep recovery away from an active recording.

During the 10E field check, choose a speaker at low volume, open **Audio output → Output & delay** and try **Remember**. Restart with playback stopped. Confirm System default is selected, reconnect the saved output, then try the delay against a TV picture. Verify that **Go live** keeps the adjustment and **Reset** clears it. With an AirPlay receiver in sight, check the first code, a second connection after restart and **Forget**.

Combine the 9C field check with the weekly trial. Follow a live game, start a recording, hide and restore the window, then check the saved show and the return to live radio. Confirm the recording indicator is clear in compact mode. Keep Yakker and Sportray available during the trial.

Review the [Phase 8C shortlist](docs/artwork/venue-sprint.md#first-sprint) against the new city views. Check native rendering and memory over a full game with the optimized artwork. Repeat the Linux recording workflow on a real broadcast. Verify physical output changes and the portal chooser. Continue the weekly trial on the active import. Field-test 7B with a real Linux login, notification delivery and sleep protection. Try the compact picker, loop preview and Play original during the trial. Decide which optional legacy controls still matter after daily use. Run native Windows and macOS builds, packaged import, playback, switching and rollback as hosts become available.
