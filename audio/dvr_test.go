package main

import (
	"bytes"
	"encoding/json"
	"math"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/joega/a-sports-app/audio/internal/recording"
)

// Drive the same command, tick and snapshot boundary as the pipe, including
// asynchronous export completion. No real output device or public stream.
func testDVR(t *testing.T, folder string) *dvrSession {
	t.Helper()
	r, err := newRadio(true)
	if err != nil {
		t.Fatal(err)
	}
	d := openDVR(r, folder)
	t.Cleanup(d.close)
	if d.initError != nil {
		t.Fatal(d.initError)
	}
	return d
}

func dvrCommand(t *testing.T, d *dvrSession, cmd libraryRequest, wantError bool) reply {
	t.Helper()
	cmd.Revision = d.store.Snapshot().Revision
	if err := d.apply(request{Op: "dvr", DVR: &cmd}); err != nil {
		t.Fatalf("library command escaped to radio: %v", err)
	}
	s := d.snapshot(1, nil)
	if s.Result == nil && cmd.Action == "export" {
		s = waitDVR(t, d, func(s reply) bool { return s.Result != nil })
	}
	if !s.OK || s.Result == nil || s.Result.Action != cmd.Action || (s.Result.Error != "") != wantError || s.Library == nil {
		t.Fatalf("%s result %+v, expected error %v", cmd.Action, s.Result, wantError)
	}
	if d.snapshot(2, nil).Result != nil {
		t.Fatal("library command result repeated")
	}
	return s
}

func waitDVR(t *testing.T, d *dvrSession, ready func(reply) bool) reply {
	t.Helper()
	for deadline := time.Now().Add(8 * time.Second); time.Now().Before(deadline); {
		active, err := d.tick()
		if err != nil {
			t.Fatal(err)
		}
		if active {
			s := d.snapshot(0, nil)
			if ready(s) {
				return s
			}
			if s.Result != nil && s.Result.Error != "" {
				t.Fatalf("unexpected DVR failure: %+v", s.Result)
			}
		}
		time.Sleep(10 * time.Millisecond)
	}
	t.Fatalf("timeout waiting for session, saved=%+v preview=%+v", d.saved.Head(), d.preview.Head())
	return reply{}
}

func TestDVRLiveCutAndClipLibrary(t *testing.T) {
	d := testDVR(t, t.TempDir())
	freeze := libraryRequest{Action: "freeze", Kind: "live", StationName: "Local radio"}
	dvrCommand(t, d, freeze, true)
	h, err := newHistoryPlayer(5)
	if err != nil {
		t.Fatal(err)
	}
	d.history, d.cancel, d.done = h, func() {}, make(chan struct{})
	close(d.done)
	h.paused = true
	feed(t, h, 7)
	seekFrame(h, 5*Rate)
	s := dvrCommand(t, d, freeze, false)
	cut := s.Result.Cut.(map[string]any)
	peaks := cut["peaks"].([]float64)
	if cut["durationMs"] != int64(3000) || len(peaks) != peakCount || slices.Max(peaks) == 0 {
		t.Fatal("unexpected live selection", cut)
	}
	// Expire the entire original selection before previewing and exporting.
	feed(t, h, 6)
	_, cursor, _ := h.Stats()
	preview := libraryRequest{Action: "preview", FromMs: 100, ToMs: 600}
	dvrCommand(t, d, libraryRequest{Action: "preview", FromMs: 100, ToMs: 3001}, true)
	if !dvrCommand(t, d, preview, false).Previewing {
		t.Fatal("preview did not begin")
	}
	waitDVR(t, d, func(s reply) bool { return !s.Previewing })
	if _, after, _ := h.Stats(); after != cursor {
		t.Fatal("preview advanced paused radio")
	}
	path := filepath.Join(t.TempDir(), "Call.opus")
	export := libraryRequest{Action: "export", FromMs: 100, ToMs: 600, Title: "  Call  ", Path: path}
	s = dvrCommand(t, d, export, false)
	if len(s.Library.Clips) != 1 {
		t.Fatal(s.Library.Clips)
	}
	clip := s.Library.Clips[0]
	if !clip.Playable || clip.Title != "Call" || clip.DurationSeconds != .5 || clip.SourceStart != .1 ||
		clip.SourceTitle != freeze.StationName || clip.SourceRecordingID != "" {
		t.Fatal(clip)
	}
	before, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	dvrCommand(t, d, export, true) // never overwrite
	export.Path = "relative.opus"
	dvrCommand(t, d, export, true)
	// A failed replacement must not leave the old source available for export.
	dvrCommand(t, d, libraryRequest{Action: "freeze", Kind: "recording", ID: "missing"}, true)
	dvrCommand(t, d, preview, true)
	seekFrame(h, h.end)
	dvrCommand(t, d, freeze, false)
	dvrCommand(t, d, libraryRequest{Action: "release"}, false)
	dvrCommand(t, d, preview, true)
	play := libraryRequest{Action: "playSaved", Kind: "clip", ID: clip.ID}
	dvrCommand(t, d, play, false)
	waitDVR(t, d, func(s reply) bool {
		return s.SavedType == "clip" && s.SavedID == clip.ID && s.Position > 0
	})
	dvrCommand(t, d, libraryRequest{Action: "delete", Kind: "clip", ID: clip.ID}, true)
	dvrCommand(t, d, libraryRequest{Action: "bookmark", ID: clip.ID, Title: "Mark"}, true)
	dvrCommand(t, d, libraryRequest{Action: "freeze", Kind: "clip", ID: clip.ID}, false)
	retrim := libraryRequest{Action: "export", FromMs: 50, ToMs: 350, Title: "Replay", Path: path}
	dvrCommand(t, d, retrim, true)
	retrim.Path = filepath.Join(filepath.Dir(path), "Replay.opus")
	s = dvrCommand(t, d, retrim, false)
	if len(s.Library.Clips) != 2 || s.Library.Clips[0].SourceRecordingID != "" ||
		s.Library.Clips[0].SourceStart != .15 || s.Library.Clips[0].SourceTitle != freeze.StationName ||
		s.Library.Clips[1].ID != clip.ID {
		t.Fatal("lost live provenance or changed parent", s.Library.Clips)
	}
	after, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(before, after) {
		t.Fatal("re-export changed the parent clip on disk")
	}
	if err := d.apply(request{Op: "stop"}); err != nil {
		t.Fatal(err)
	}
	moved := filepath.Join(filepath.Dir(path), "Moved.opus")
	if err := os.Rename(path, moved); err != nil {
		t.Fatal(err)
	}
	dvrCommand(t, d, play, true)
	dvrCommand(t, d, libraryRequest{Action: "locate", ID: clip.ID, Kind: "clip", Path: moved}, false)
	if got := dvrCommand(t, d, libraryRequest{Action: "reveal", ID: clip.ID, Kind: "clip"}, false).Result.Path; got != moved {
		t.Fatal(got)
	}
	dvrCommand(t, d, libraryRequest{Action: "remove", ID: clip.ID, Kind: "clip"}, false)
	if err := verifyClip(t.Context(), moved, Rate/2); err != nil {
		t.Fatal("removed audio with entry", err)
	}
}

func TestDVRRecordingPlaybackBookmarkAndCut(t *testing.T) {
	// A second burst after recorder startup forces complete pages onto disk.
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Write(fixture[:30000])
		w.(http.Flusher).Flush()
		select {
		case <-r.Context().Done():
			return
		case <-time.After(1200 * time.Millisecond):
		}
		w.Write(fixture[30000:60000])
		w.(http.Flusher).Flush()
		<-r.Context().Done()
	}))
	t.Cleanup(server.Close)
	d := testDVR(t, t.TempDir())
	schedule := recording.Schedule{StationID: "custom-station", StationName: "Radio", StreamURL: server.URL, Label: "Match"}
	record := libraryRequest{Action: "record", Schedule: schedule}
	dvrCommand(t, d, record, true)
	record.DurationMinutes = 1
	s := dvrCommand(t, d, record, false)
	if s.Library.ActiveCount != 1 || len(s.Library.Recordings) != 1 {
		t.Fatal(s.Library)
	}
	row := s.Library.Recordings[0]
	path := filepath.Join(row.Folder, row.Filename)
	for deadline := time.Now().Add(6 * time.Second); ; {
		if result, err := probeOpus(t.Context(), path); err == nil && result.DurationSeconds > 1.5 {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("recorder did not publish playable pages")
		}
		time.Sleep(20 * time.Millisecond)
	}
	s = dvrCommand(t, d, libraryRequest{Action: "stopRecord", ID: row.ID, StopSource: "library"}, false)
	if s.Library.ActiveCount != 0 {
		s = waitDVR(t, d, func(s reply) bool { return s.Library != nil && s.Library.ActiveCount == 0 })
	}
	row = s.Library.Recordings[0]
	if !row.Playable || row.Status != "partial" || row.Reason != "stopped by user via Library" {
		t.Fatal(row)
	}
	play := libraryRequest{Action: "playSaved", ID: row.ID, Kind: "recording"}
	dvrCommand(t, d, play, false)
	waitDVR(t, d, func(s reply) bool { return s.SavedID == row.ID && s.Position > 0 })
	if err := d.apply(request{Op: "pause"}); err != nil {
		t.Fatal(err)
	}
	pos := 750
	if err := d.apply(request{Op: "seek", Position: &pos}); err != nil {
		t.Fatal(err)
	}
	s = dvrCommand(t, d, libraryRequest{Action: "speed", Speed: 1.5}, false)
	if s.State != "paused" || s.Speed != 1.5 || s.Position != pos {
		t.Fatal(s.State, s.Speed, s.Position)
	}
	if err := d.apply(request{Op: "tune", Generation: 1, Station: "missing"}); err == nil {
		t.Fatal("invalid tune accepted")
	}
	s = dvrCommand(t, d, libraryRequest{Action: "speed", Speed: 3}, true)
	if s.SavedID != row.ID || s.Position != pos || s.Speed != 1.5 || s.State != "paused" {
		t.Fatal("invalid command displaced saved playback")
	}
	s = dvrCommand(t, d, libraryRequest{Action: "bookmark", ID: row.ID, Title: "Goal"}, false)
	saved := s.Library.Recordings[0]
	if saved.ResumePosition != .75 || len(saved.Bookmarks) != 1 || saved.Bookmarks[0].Position != .75 {
		t.Fatal(saved)
	}
	freeze := libraryRequest{Action: "freeze", Kind: "recording", ID: row.ID, PositionMs: &pos}
	dvrCommand(t, d, freeze, false)
	dvrCommand(t, d, libraryRequest{Action: "preview", FromMs: 100, ToMs: 400}, false)
	waitDVR(t, d, func(s reply) bool { return !s.Previewing && s.Position == pos && s.State == "paused" })
	s = dvrCommand(t, d, libraryRequest{Action: "export", FromMs: 100, ToMs: 400, Title: "Replay", Path: filepath.Join(t.TempDir(), "replay.opus")}, false)
	clip := s.Library.Clips[0]
	if clip.SourceRecordingID != row.ID || clip.SourceTitle != row.Label || math.Abs(clip.SourceStart-.85) > 1e-6 || clip.DurationSeconds != .3 {
		t.Fatal(clip)
	}
	if err := d.apply(request{Op: "stop"}); err != nil {
		t.Fatal(err)
	}
	s = dvrCommand(t, d, play, false)
	if s.Position < pos || s.Position > pos+200 {
		t.Fatal("incorrect resume", s.Position)
	}
	dvrCommand(t, d, libraryRequest{Action: "removeBookmark", ID: row.ID, BookmarkID: saved.Bookmarks[0].ID}, false)
	end := int(row.DurationSeconds*1000) - 150
	if err := d.apply(request{Op: "seek", Position: &end}); err != nil {
		t.Fatal(err)
	}
	// Render can reach EOF between tick's Drain and snapshot's Head. Allow
	// the next tick to persist completion before inspecting the saved row.
	waitDVR(t, d, func(s reply) bool {
		return s.Position == s.Duration && s.State == "paused" && d.store.Snapshot().Recordings[0].PlaybackCompleted
	})
	row = d.store.Snapshot().Recordings[0]
	if !row.PlaybackCompleted || row.ResumePosition != 0 || len(row.Bookmarks) != 0 {
		t.Fatal(row)
	}
}

func TestDVRScheduleProtocolHidesPrivateStream(t *testing.T) {
	r, err := newRadio(true)
	if err != nil {
		t.Fatal(err)
	}
	d := openDVR(r, t.TempDir())
	if d.initError != nil {
		t.Fatal(d.initError)
	}
	schedule := recording.Schedule{
		ID: "tomorrow", Label: "Preview", Kind: "once", Enabled: true,
		Date:      time.Now().UTC().AddDate(0, 0, 1).Format(time.DateOnly),
		StartTime: "12:00", EndTime: "13:00", Timezone: "UTC",
		StationID: "custom-private", StationName: "Test",
		StreamURL: "https://stream.invalid/radio?key=private-token",
	}
	var in, out bytes.Buffer
	enc := json.NewEncoder(&in)
	for i, action := range []string{"hello", "preflight", "schedule", "refresh", "quit"} {
		c := request{Op: action, Version: version, ID: uint64(i + 1)}
		if i > 0 && i < 4 {
			c.Op = "dvr"
			c.DVR = &libraryRequest{Action: action, Revision: 1, Schedule: schedule}
		}
		if err := enc.Encode(c); err != nil {
			t.Fatal(err)
		}
	}
	if err := serve(d, &in, &out); err != nil {
		t.Fatal(err)
	}
	if bytes.Contains(out.Bytes(), []byte("private-token")) {
		t.Fatal("private stream leaked in reply")
	}
	dec := json.NewDecoder(&out)
	for id := uint64(1); id <= 5; {
		s := reply{dvrFields: &dvrFields{}}
		if err := dec.Decode(&s); err != nil {
			t.Fatal(err)
		}
		if s.ID == 0 {
			continue
		}
		if s.ID != id || !s.OK || (s.Result != nil && s.Result.Error != "") {
			t.Fatalf("reply %d: %+v", id, s.Result)
		}
		if id == 2 && (s.Result == nil || s.Result.Preview == nil || s.Library == nil || len(s.Library.Schedules) != 0) {
			t.Fatal("preflight changed the schedule")
		}
		if (id == 3 || id == 4) && (s.Library == nil || len(s.Library.Schedules) != 1 || s.Library.Schedules[0].NextStart == "") {
			t.Fatal("schedule was not saved")
		}
		id++
	}
}

func TestDVRSkipAiring(t *testing.T) {
	d := testDVR(t, t.TempDir())
	tomorrow := time.Now().UTC().AddDate(0, 0, 1)
	s := recording.Schedule{
		ID: "weekly", Enabled: true, Weekdays: []int{int(tomorrow.Weekday())},
		StartTime: "12:00", EndTime: "13:00", Timezone: "UTC",
		StationID: "custom-skip", StationName: "Test", StreamURL: "https://stream.invalid/radio",
	}
	dvrCommand(t, d, libraryRequest{Action: "schedule", Schedule: s}, false)
	for _, action := range []string{"skipAiring", "restoreAiring"} {
		var cmd libraryRequest
		if err := json.Unmarshal([]byte(`{"action":"`+action+`","id":"weekly","occurrenceKey":"weekly:`+tomorrow.Format(time.DateOnly)+`"}`), &cmd); err != nil {
			t.Fatal(err)
		}
		f := dvrCommand(t, d, cmd, false).Library.Forecast
		if f == nil || len(f.Occurrences) != 1 || f.Occurrences[0].Skipped != (action == "skipAiring") {
			t.Fatalf("incorrect %s forecast: %+v", action, f)
		}
	}
}

func TestDVRLoopUntilEndPreview(t *testing.T) {
	d := testDVR(t, t.TempDir())
	d.frozen = &FrozenAudio{frames: Rate, tail: make([]int16, 2*Rate)}
	preview := libraryRequest{Action: "preview", FromMs: 123, ToMs: 160, Loop: true}
	dvrCommand(t, d, preview, false)
	// Observe the actual output clock crossing the 37 ms seam. The managed
	// preview must stay active through ticks that retire a one-shot cut.
	var previous int64
	waitDVR(t, d, func(s reply) bool {
		if !s.Previewing || s.PreviewMs < 0 || s.PreviewMs >= preview.ToMs-preview.FromMs {
			t.Fatal("loop ended or escaped the selection", s.Previewing, s.PreviewMs)
		}
		wrapped := s.PreviewMs < previous
		previous = s.PreviewMs
		return wrapped
	})
	s := dvrCommand(t, d, libraryRequest{Action: "endPreview"}, false)
	if s.Previewing || s.PreviewMs != 0 || d.frozen == nil {
		t.Fatal("stop failed to release the loop or discarded the cut")
	}
}

func TestDVRTeamSchedule(t *testing.T) {
	d := testDVR(t, t.TempDir())
	s := recording.Schedule{ID: "team-nhl-123", TeamGame: "nhl:123", TeamIDs: []string{"nhl:6"}, Kind: "once", Enabled: true,
		Date: time.Now().UTC().AddDate(0, 0, 1).Format(time.DateOnly), StartTime: "10:00", EndTime: "10:01", Timezone: "UTC",
		StationID: "custom-private", StationName: "Test", StreamURL: "https://stream.invalid/radio?key=private-token"}
	settings := d.store.Snapshot().Settings
	settings.FreeSpaceReserveBytes = 0
	dvrCommand(t, d, libraryRequest{Action: "settings", Settings: settings}, false)
	dvrCommand(t, d, libraryRequest{Action: "schedule", Schedule: s}, true)
	saved := dvrCommand(t, d, libraryRequest{Action: "teamSchedule", Schedule: s}, false)
	row := saved.Library.Schedules[0]
	if row.TeamGame != s.TeamGame || !slices.Equal(row.TeamIDs, s.TeamIDs) || row.StreamURL != "" {
		t.Fatal("incorrect team snapshot")
	}
	dvrCommand(t, d, libraryRequest{Action: "teamCancel", ID: s.ID}, false)
}
