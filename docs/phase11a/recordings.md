# Recording and Library workflows compared with Yakker

Compared A Sports App `08f145f` with Yakker `d1449db`. Paths starting with `yakker/` refer to the sibling checkout. The comparison follows the desktop player through its recording helper. Named tests identify coverage. Real broadcasts and login sessions remain field checks.

## Corrected in this pass

**Missed shows now offer a next step.** Yakker’s `tools/desktop/schedule_list.go` and `TestScheduleHelp` mapped failures to actions. [Schedules.qml](../../ui/Schedules.qml) previously showed just the reason. It now keeps that reason and opens Storage for disk problems, Recorder for downtime or the matching schedule for conflicts and clock changes. Unknown failures and deleted rules lead to the missed entry in Recordings. [LiveAudioTests::missedRecordingActions](../../tests/live_audio.cpp) exercises those routes, title masking and disabled actions during a pending request. The app retains older misses even after a successful run. Yakker shows only the latest attempt per rule.

**Playback shortcuts match Yakker more closely.** The player again offers 1.75× and accepts a blank bookmark name, filling it with the actual playback time as in `tools/desktop/workspace.go`. Like `tools/desktop/media.go`, the app blocks next and previous station commands while editing a clip. `liveSession(dvr)` checked paused speed changes, both kinds of bookmark and the desktop commands in the editor.

## Remaining gaps in order of impact

This list records the 11A findings. [Phase 11C](../../ROADMAP.md#11c--recording-recovery-and-endurance)
resolved items 1 and 3. Clip re-editing and a combined bookmark list remain
decisions for the weekly trial.

1. **Resuming an interrupted show requires picking the right part.** Yakker’s `tools/desktop/workspace.go` groups parts. Its `tools/go-player/listen.go` and `TestResumeSelection` use the last played part and skip missing or completed audio. [LibraryItems.qml](../../ui/LibraryItems.qml) lists separate rows. [library.go](../../audio/library.go) resumes the chosen row and queues later playable parts. Add a show-level Resume action using the existing show ID and test a restart with a missing middle part.
2. **A saved highlight cannot be trimmed again.** Yakker’s `tools/desktop/cuts.go` freezes a playing clip and retains its original recording. [PlaybackShortcuts.qml](../../ui/PlaybackShortcuts.qml) excludes saved clips and the helper accepts only live or recording sources for edits. Allow a second export to a new file and test that Play original adds both trim offsets, including on a recovered part.
3. **Capture details are incomplete.** Yakker’s `tools/desktop/recording_details.go` compares scheduled, padded and actual windows, shows file size and filename, and offers Previous and Next. [LibraryDetail.qml](../../ui/LibraryDetail.qml) reports part number, estimated gap or partial interval. Add the three windows and adjacent-part navigation so a listener can investigate a missing ending without guessing from duration.
4. **Bookmarks are per recording.** Yakker also offers a list across all shows. Evaluate whether that view is worth adding alongside Library search.

## Workflows retained

| User task | Implementation and evidence |
| --- | --- |
| Record another station while listening | [RecordDialog.qml](../../ui/RecordDialog.qml) and [dvr.go](../../audio/dvr.go) start independent jobs. [libraryControls](../../tests/live_audio.cpp) checks the listening station and buffer while recording a second station. [TestStartNowRespectsConcurrencyAndReserve](../../audio/internal/recording/manager_test.go) checks limits. |
| Schedule once or weekly | Yakker’s `tools/desktop/schedule.go` review flow carries over with zones, overnight times, storage and overlap checks. Pause and resume are inside Edit. See [TestPaddingPreviewAcrossMidnightAndDST](../../audio/internal/recording/schedule_test.go) and [TestSchedulePreflightChecksLaterWeeklyOccurrencesForSimultaneousUse](../../audio/internal/recording/preflight_test.go). |
| Recover, replay and manage audio | [recorder_recovery.py](../../tests/recorder_recovery.py) checks one writer, the preserved interrupted file and linked playback. [TestPlaybackBookmarkRetainsPartAndCompletionAfterReopen](../../audio/internal/recording/shows_test.go) covers progress. [TestRecordingRelinkAndSafeRemoval and TestClipDeleteVerifiesContents](../../audio/internal/recording/library_test.go) cover file handling. |
| Save a highlight | [ClipDialog.qml](../../ui/ClipDialog.qml) supports waveform trimming, edge previews, loop and Opus export. [TestDVRLiveCutAndClipLibrary and TestDVRRecordingPlaybackBookmarkAndCut](../../audio/dvr_test.go) cover both sources. [checkRecoveredClip](../../audio/clip_source_test.go) verifies source identity and timing after interruption. |
| Record after Quit on Linux | Yakker’s `tools/desktop/recorder.go` and [login_linux.go](../../audio/internal/recording/login_linux.go) preserve a single recorder owner. [login_recorder.py](../../tests/login_recorder.py) uses a stand-in for systemd to check opt-in, capture across clients, retry, private notices and idle disable. [TestIdleHandoffPreservesUnprocessedOccurrences](../../audio/internal/recording/handoff_test.go) checks the transition. |

## Product choices and field checks

- Game coverage raises the padding limit from 600 to 7,200 seconds per side in [schedule.go](../../audio/internal/recording/schedule.go). The app reviews changed starts before saving. Later game changes still require reviewing the saved rule.
- Yakker offers an idle recorder update. The app’s [documented refresh](../../README.md#unattended-recording) requires switching to local while idle and enabling login again. Retry leaves a connected owner running. Sleep protection applies during capture and cannot wake the computer.
- **11C** should exercise simultaneous long captures, interruption and replay. **11D** should check a real signed-in Linux session through Quit, notifications, sleep protection and the weekly schedule. **11E** should check packaged local capture, recovery and file operations on Windows and macOS.
