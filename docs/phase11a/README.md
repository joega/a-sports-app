# Can A Sports App replace Yakker and Sportray?

**Use the combined app for the weekly trial. Keep both older apps available.** The most important remaining checks are hearing the actual game on the suggested stream and recovering a real scheduled recording after an interruption. A valid station address and a playable local test file establish neither outcome.

The December 21, 2026 review compared the combined desktop app at `08f145f` with the local Yakker (`d1449db`) and Sportray (`546a494`) checkouts. Yakker also had uncommitted packaging and acceptance-test work. Neither legacy checkout was edited. The review followed controls into the player, storage, score services and automated tests, then fixed specific differences in the combined app. It did not run the older apps against personal data.

## What changed

| Task | Finding and evidence |
| --- | --- |
| Follow a game | [Sports](sports.md) covers eight scoreboards, six standings tables, scheduling, spoiler protection and alerts. `0ab8493` fixed unfinished games appearing in results and favorites that became impossible to manage when a slate disappeared. |
| Tune a station | [Radio](radio.md) covers catalog and stream behavior. `e2c4d5c` restored favorite-first results, combined filters and country search. `7af7040` kept muted startup quiet, preserved the last volume and protected against failed station writes. |
| Record and listen later | [Recordings](recordings.md) traces the helper, schedules, clips and playback. `e2c4d5c` added actions for missed shows. `51c1de6` restored 1.75× playback, unnamed bookmarks and protection against media keys retuning during a clip edit. |
| Control a hidden player | `d3f6158` fixed saved track identity and speed reporting on Linux. See the desktop review below for platform differences. |

## What still matters, in order

1. **Prove Listen during a live game in 11B.** Compare actual online programming with [the station assignments](../radio-coverage.md). Keep game-specific listings, saved choices and inferred team stations distinguishable. Record market restrictions and substitute feeds. A failed match should leave manual pairing available.
2. **Resume interrupted shows reliably in 11C.** Playback can continue across parts, but choosing the right part after a restart still takes work. Test resume from the last played part, an unavailable middle file, a completed show and a restart during recording. Compare planned, padded and captured times when diagnosing a gap.
3. **Check daily use in 11D.** During a full game, record while listening, hide the window, use compact mode, try the hardware media keys and return to local sound. Check sleep recovery separately from a live capture. Confirm one recurring show and one real alert across a full week with duplicate legacy jobs and alerts disabled. Leave the old apps installed for rollback.
4. **Close native gaps in 11E.** Test clean packages, device switching, background controls, notification activation, import and rollback on each OS. A simulated receiver or cross-build provides no listening evidence.

## Feature decisions after the trial

| Legacy feature | Current alternative | Recommendation |
| --- | --- | --- |
| Team and league filters within Following | Use Scores filters or open schedules from Teams. | Restore quick access for a single favorite, especially on an empty day. |
| Details from a cached schedule card | Open the day and match the scoreboard. The day can lack the chosen game. | Let the listener inspect cached facts even when the daily feed is unavailable. |
| Trim an already exported clip | Open the source recording if available and select the range again. | Preserve cumulative offsets and the original file if adding a second export. |
| Bookmarks across all shows | Open each recording separately. | Revisit after testing a week of shows. |
| Search custom stations by country or website | Search the saved name or city. | Add optional metadata if these fields are used. Keep stream addresses private. |

## Desktop controls and notifications

- **Linux playback.** Compare Yakker’s `tools/desktop/media.go`, `mpris_linux.go` and `tray_menu_linux.go` with [DailyTools](../../ui/DailyTools.qml), [Desktop](../../src/desktop.cpp) and [MPRIS](../../src/mpris.cpp). The tray and media keys share one session. The app shows only the station or “Saved audio” outside the window. Switching saved items changes the opaque track ID even when the display label stays identical. A speed change keeps the track ID. The desktop advertises the current playback rate. The private-bus `mediaControls` case checks the old and current seek targets, volume, position and rate. The app blocks next and previous commands during clipping, although external controllers can still display both buttons.
- **Tray and alerts.** Sportray’s `desktop/SystemTray.cpp` and `NativeNotifications.cpp` map to [Desktop](../../src/desktop.cpp) and [alert delivery](../../src/alertdelivery.cpp). The app offers tray hide, show, ticker controls and explicit quit, plus a busy-only close mode. Without a tray it exits on close. A separate Linux login recorder can continue. [Desktop tests](../../tests/desktop.cpp) cover activation, keyboard dispatch, notification actions, fallback, queue policy and file selection. The real notification shell and sleep behavior still need checks.
- **Other systems.** Yakker’s `tools/desktop/keys_windows.go` and `media_darwin.go` use native global keys and Apple’s media controls. The combined app uses Qt key events while focused, a Qt tray where available and [optional Linux D-Bus](../../cmake/Desktop.cmake). Verify background controls on actual Windows and Mac hosts. Do not assume focused key handling replaces a native background session.
- **Optional surfaces.** The [companion](../../integrations/omarchy/README.md) can show the running app, toggle playback and report the station. It does not reproduce Yakker’s station picker, volume wheel, full recording panel or Sportray’s score bar. Keep shell theme integration, the terminal player, widget updater and interactive fixture replay separate from the portable desktop. The standalone ticker remains available.

## What an import preserves

[Radio conversion](../../src/radioimport.cpp) maps Yakker desktop and widget station IDs, favorites, listening levels and rewind choices. The winning volume source also owns the unmute level. An older zero-only profile cannot reveal its original volume. Custom addresses stay in station storage. The combined picker omits Yakker’s optional country and website fields. Widget-specific notification and sleep preferences in the backup do not automatically configure the new recorder.

[Sportray conversion](../../src/sportimport.cpp) handles team and league order, watches, odds, spoiler preferences and alert choices. Ambiguous legacy IDs and expired watches need review. The [merge](../../src/migration.cpp) excludes alert history and disables alerts. [Library import](../../audio/internal/recording/migration.go) copies audio, preserves linked parts, bookmarks and clips, relocates the recording directory and pauses imported schedules. Recheck storage and recorder settings before enabling jobs.

[Migration tests](../../tests/migration.py) exercise conflicting inputs, staged copies, backup tampering, replay, repeat import and rollback. [Profile switching](../../tests/switch_profile.py) launches an isolated build. An existing imported profile needs no new import for the UI fixes. The [trial and rollback guide](../../README.md#import-from-sportray-and-yakker) remains the switch procedure.

## Verification

All 18 Linux Release test groups passed together on Qt 6.12.1 at `26a4e82`. The score suite passed 303 cases. At 150% scale, desktop navigation, a detached scoreboard, favorites without a loaded slate, schedule classification and return to the selected agenda card passed. The detached scoreboard test now waits for Qt to position the treatment buttons before clicking. It also passed eight consecutive runs at standard scale.

The run used test profiles, simulated games, local audio fixtures and private desktop services. Public station listening, physical speakers, a full-game endurance run and native Windows and macOS sessions were outside this check.
