package main

import (
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/joega/a-sports-app/audio/internal/recording"
)

func TestDVRDisconnectKeepsLiveAndLinksRemainingCapture(t *testing.T) {
	var listens, captures atomic.Int32
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "audio/mpeg")
		switch r.URL.Path {
		case "/listen":
			listens.Add(1)
		case "/record":
			if captures.Add(1) == 1 {
				// End the first connection in the middle of the promised body.
				// Enough MP3 data must arrive to recover a playable first part.
				w.Header().Set("Content-Length", "60000")
				w.Write(fixture[:30000])
				return
			}
		default:
			http.NotFound(w, r)
			return
		}
		// Prime both surviving connections and pace the 80 kb/s fixture.
		w.Write(fixture[:20000])
		w.(http.Flusher).Flush()
		tick := time.NewTicker(200 * time.Millisecond)
		defer tick.Stop()
		for offset := 20000; offset+2000 <= len(fixture); offset += 2000 {
			select {
			case <-r.Context().Done():
				return
			case <-tick.C:
				if _, err := w.Write(fixture[offset : offset+2000]); err != nil {
					return
				}
				w.(http.Flusher).Flush()
			}
		}
	}))
	t.Cleanup(server.Close)
	d := testDVR(t, t.TempDir())
	if err := d.apply(request{Op: "tune", Station: "custom-a", StreamURL: server.URL + "/listen", Generation: 1}); err != nil {
		t.Fatal(err)
	}
	before := waitDVR(t, d, func(s reply) bool { return s.Playing && s.Position > 0 })
	history := d.history
	s := dvrCommand(t, d, libraryRequest{Action: "record", DurationMinutes: 1, Schedule: recording.Schedule{
		StationID: "custom-b", StationName: "Radio B", StreamURL: server.URL + "/record", Label: "Broadcast",
	}}, false)
	firstID := s.Library.Recordings[0].ID
	live := func(s reply) {
		t.Helper()
		if d.history != history || s.Station != "custom-a" || s.Generation != 1 || !s.Playing || s.State != "playing" || s.Position < before.Position {
			t.Fatalf("capture interrupted listening: %s %s generation %d at %dms", s.Station, s.State, s.Generation, s.Position)
		}
	}
	var next recording.Recording
	waitDVR(t, d, func(s reply) bool {
		live(s)
		if s.Library != nil {
			if s.Library.ActiveCount > 1 || len(s.Library.Recordings) > 2 {
				t.Fatal("duplicate job", s.Library)
			}
			for _, row := range s.Library.Recordings {
				if row.ParentID == firstID && row.Status == "recording" {
					next = row
				}
			}
		}
		if next.ID == "" {
			return false
		}
		// Wait until the continuation has flushed a complete page before stop.
		_, err := probeOpus(t.Context(), filepath.Join(next.Folder, next.Filename))
		return err == nil
	})
	s = dvrCommand(t, d, libraryRequest{Action: "stopRecord", ID: next.ID}, false)
	if s.Library.ActiveCount != 0 {
		s = waitDVR(t, d, func(s reply) bool {
			live(s)
			return s.Library != nil && s.Library.ActiveCount == 0
		})
	}
	live(s)
	if listens.Load() != 1 || captures.Load() != 2 || s.Position <= before.Position || s.Duration <= before.Duration {
		t.Fatalf("connections %d/%d, live %d/%d -> %d/%d", listens.Load(), captures.Load(), before.Position, before.Duration, s.Position, s.Duration)
	}
	parts := s.Library.Recordings
	if len(parts) != 2 {
		t.Fatal(parts)
	}
	first, second := parts[0], parts[1]
	if first.ID != firstID {
		first, second = second, first
	}
	if first.Status != "partial" || !strings.Contains(first.Reason, "interrupted") ||
		second.Status != "partial" || second.Reason != "stopped by user" || second.ParentID != first.ID ||
		first.ShowID == "" || first.ShowID != second.ShowID || first.CaptureEnd != second.CaptureEnd ||
		second.StartedAt <= first.EndedAt || second.StartedAt >= first.CaptureEnd {
		t.Fatalf("lost interruption or original capture window: %+v", parts)
	}
	if first.ShowPart != 1 || second.ShowPart != 2 {
		t.Fatal("incorrect recovered part numbers", parts)
	}
	for _, part := range parts {
		if part.ShowResumeID != firstID || part.ShowResumeState != "play" {
			t.Fatal("missing show action on recovered part", part)
		}
		if !part.Playable || part.DurationSeconds <= 0 {
			t.Fatal(part)
		}
		if err := verifyClip(t.Context(), filepath.Join(part.Folder, part.Filename), frames(part.DurationSeconds)); err != nil {
			t.Fatal(err)
		}
	}
	// Listening stayed on A throughout recovery. Now deliberately switch to
	// the first saved part and verify the deck continues into the second.
	dvrCommand(t, d, libraryRequest{Action: "playSaved", Kind: "recording", ID: firstID}, false)
	waitDVR(t, d, func(s reply) bool { return s.SavedID == second.ID && s.Position > 0 })
	t.Run("clip from relocated continuation", func(t *testing.T) { checkRecoveredClip(t, d, second) })
}
