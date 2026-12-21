# Yakker radio playback and stations

Compared Yakker Desktop `d1449db` with A Sports App `08f145f` and the Phase 11A picker changes. Yakker paths below are relative to `../yakker/tools/desktop/`. This review covers the desktop radio and compact player. It excludes recording, migration and system integrations.

## Findings in priority order

1. **Unexpected volume after restart.** At baseline, muting at 37% saved zero. After restarting, unmute used the 68% default because `ui/Session.qml` kept the previous level only in memory. Yakker saves volume and mute separately in `settings_listening.go`. Its `TestListeningRestart` checks this exact combination. Verify that restarting muted stays silent and unmuting restores 37%.
2. **Failed saves could change the session.** At baseline, `ui/Session.qml` changed favorites even on profile write failure and stopped the selected station before its removal succeeded. Yakker’s `settings.go` rolls back failed changes and stops only after saving. Check both failure paths with a temporary profile and verify selection, sound and hearts remain unchanged.
3. **Custom directory details are incomplete.** Yakker’s `settings.go` and `browser.go` store and search an optional country and website. `ui/StationEditor.qml` and `src/stations.cpp` retain only ID, name, city and stream address. A listener cannot find a custom station by country or website alone. Add optional fields and test save, reopen, search and edit against `browser_test.go`’s custom station cases. Keep stream addresses out of search results.

## Picker changes in this pass

`ui/StationSearch.js` and `ui/StationList.qml` now put favorites first within matching results, combine Favorites with a category and recognize England for GB. Pressing F follows the station when it moves. Removing a station from a favorites-only list selects the nearest remaining row. Compare Yakker’s `TestStationBrowserSearchAndSelection` in `browser_test.go`.

A direct JavaScript check against the bundled catalog confirmed all 37 entries, three England matches, favorite-first Boston news results and separate favorite sports and news results. `tests/live_audio.cpp` adds Qt checks in `liveSession`’s `controls` row, including two F presses on WBUR. The JavaScript check does not exercise Qt focus.

## Existing coverage

| Workflow | Evidence inspected |
| --- | --- |
| Choose while stopped, switch while listening, edit or remove a custom stream, set a 1–240 minute sleep timer | The bundled `audio/stations.json` is byte-identical to Yakker’s root catalog. Compare `settings.go` and `browser.go` with `ui/Session.qml`, `ui/CompactStations.qml` and `tests/live_audio.cpp`’s loopback checks. |
| Pause, scrub, skip 30 seconds, go live and adjust history | Yakker’s `session.go`, `gio.go` and `TestTemporaryReplay` correspond to `ui/LivePlayer.qml`, `audio/live.go` and `audio/stations_test.go`’s `TestRewindSettings`. Live only allows a temporary 15-minute pause buffer. Go live clears it. Other choices are 5, 15 and 30 minutes. |
| MP3, AAC, HLS, ICY titles and recovery | Compare Yakker’s `../go-player/engine/stream.go` with `audio/stream.go`. See `TestLocalFormats`, `TestIcyAndStalledStream` and `TestReconnectPreservesPause` in `audio/live_test.go`. `tests/live_audio.cpp` checks title suppression while behind live. |
| Keyboard transport | `ui/PlaybackShortcuts.qml` maps P, M, G, R, brackets and volume arrows from `gio.go`. `ui/Main.qml` supplies Ctrl+E, Ctrl+F and Ctrl+K. The loopback test checks that typing playback letters in search leaves the player idle. |

## Deliberate differences and limits

- Desktop search in compact mode stays compact. Yakker expands the window. When stopped, use P or R to start the selected station. Yakker also starts it with G.
- Editing a playing custom URL takes effect on retune. Yakker stops the stream on save. The app explicitly tests uninterrupted playback in `radioControls`.
- The app caps custom stations at 64 and stream URLs at 2,048 bytes. Yakker allows URLs up to 4,096 bytes. Keep validation explicit when evaluating longer addresses.
- Initial connection failure offers Retry after four failed attempts without enough audio to start. Established streams keep reconnecting. No public station or physical output was exercised for this review.
