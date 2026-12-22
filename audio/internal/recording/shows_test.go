package recording

import (
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestShowIdentityKeepsOccurrencesSeparateAndSurvivesDeletion(t *testing.T) {
	part := func(id, parent, occurrence, start string) entry {
		return entry{Recording: Recording{ID: id, ParentID: parent, ScheduleID: "weekly", StationID: "station", Label: "Same title", PlannedStart: start, PlannedEnd: start + "-end"}, Occurrence: occurrence}
	}
	a := part("original", "", "weekly:2026-01-05", "one")
	b := part("retry", a.ID, a.Occurrence, "one")
	c := part("remainder", b.ID, a.Occurrence, "one")
	next := part("next-week", "", "weekly:2026-01-12", "two")
	summary := part("summary", "", a.Occurrence, "summary-window")
	ids := recordingShowIDs([]entry{c, next, a, summary, b})
	if ids[a.ID] != ids[b.ID] || ids[a.ID] != ids[c.ID] || ids[a.ID] == ids[next.ID] || ids[a.ID] == ids[summary.ID] {
		t.Fatal("wrong occurrence grouping", ids)
	}
	remaining := recordingShowIDs([]entry{c})
	if remaining[c.ID] != ids[a.ID] {
		t.Fatal("deleting predecessors changed occurrence identity")
	}
	// Old indexes can still use links, including siblings with a deleted parent.
	a.Occurrence, b.Occurrence, c.Occurrence = "", "", ""
	c.ParentID = a.ID
	legacy := recordingShowIDs([]entry{c, b})
	if legacy[b.ID] != legacy[c.ID] {
		t.Fatal("legacy siblings split after parent deletion")
	}
	other := part("unrelated", "", "", "one")
	legacy = recordingShowIDs([]entry{a, b, c, other})
	if legacy[a.ID] != legacy[c.ID] || legacy[a.ID] == legacy[other.ID] {
		t.Fatal("legacy links were ignored or unrelated recordings merged")
	}
}

func TestPlaybackBookmarkRetainsPartAndCompletionAfterReopen(t *testing.T) {
	m, now, _ := engineFixture(t)
	if err := m.StartNow(m.Snapshot().Revision, rule("unused"), time.Minute); err != nil {
		t.Fatal(err)
	}
	id := m.Snapshot().Recordings[0].ID
	if err := m.StopRecording(m.Snapshot().Revision, id); err != nil {
		t.Fatal(err)
	}
	waitFinished(t, m)
	// A second retained part shares the frozen occurrence and audio fixture.
	m.mu.Lock()
	s := m.state.clone()
	b := s.Recordings[0]
	b.ID, b.ParentID, b.Filename = "second", id, ""
	s.Recordings = append(s.Recordings, b)
	err := m.commit(s)
	m.mu.Unlock()
	if err != nil {
		t.Fatal(err)
	}
	revision := m.Snapshot().Revision
	if err := m.SetPlaybackProgress(id, 0, true); err != nil {
		t.Fatal(err)
	}
	if err := m.SetPlaybackPosition("second", 2); err != nil {
		t.Fatal(err)
	}
	// Selecting the original again at zero must become the latest bookmark,
	// even with an unchanged/retreating clock and unchanged position.
	*now = now.Add(-time.Hour)
	if err := m.SetPlaybackPosition(id, 0); err != nil {
		t.Fatal(err)
	}
	if m.Snapshot().Revision != revision {
		t.Fatal("playback checkpoint invalidated editing drafts")
	}
	if err := m.Close(); err != nil {
		t.Fatal(err)
	}
	state, err := loadState(m.path)
	if err != nil {
		t.Fatal(err)
	}
	a, b := state.Recordings[0], state.Recordings[1]
	if a.PlaybackCompleted || !parseTime(a.LastPlayedAt).After(parseTime(b.LastPlayedAt)) || b.ResumePosition != 2 {
		t.Fatalf("lost bookmark or invalidated drafts: %+v %+v", a, b)
	}
	if a.ShowID != "" {
		t.Fatal("derived show identity leaked into the index")
	}
	if err := m.SetPlaybackProgress(id, 0, true); err == nil {
		t.Fatal("closed manager accepted a bookmark")
	}
	state.Recordings[0].LastPlayedAt = "invalid"
	if validateState(state) == nil {
		t.Fatal("invalid bookmark timestamp accepted")
	}
	// Snapshot-derived identities do not require an index rewrite.
	before, _ := os.ReadFile(m.path)
	m.Snapshot()
	after, _ := os.ReadFile(m.path)
	if string(before) != string(after) {
		t.Fatal("snapshot wrote the index")
	}
}

// Based on Yakker tools/go-player/listen_test.go TestResumeSelection.
func TestShowResumeSelection(t *testing.T) {
	rows := []Recording{
		{ID: "third", ShowID: "show", Playable: true, StartedAt: "2026-01-01T02:00:00Z", DurationSeconds: 20},
		{ID: "first", ShowID: "show", Playable: true, PlannedStart: "2026-01-01T00:00:00Z", DurationSeconds: 20},
		{ID: "missing", ShowID: "show", StartedAt: "2026-01-01T01:00:00Z"},
		{ID: "other", ShowID: "different", Playable: true, LastPlayedAt: "2026-01-03T00:00:00Z"},
	}
	third, first, missing := &rows[0], &rows[1], &rows[2]
	check := func(id string, pos float64, state string) {
		t.Helper()
		AnnotateShowResume(rows)
		for _, r := range rows[:3] {
			if r.ShowResumeID != id || r.ShowResumePosition != pos || r.ShowResumeState != state {
				t.Fatalf("want %s %s at %v, got %+v", state, id, pos, r)
			}
		}
		if first.ShowPart != 1 || missing.ShowPart != 2 || third.ShowPart != 3 || rows[3].ShowPart != 0 {
			t.Fatal("incorrect part numbers", rows)
		}
		if rows[3].ShowResumeID != "" || first.ID != "first" || third.ID != "third" {
			t.Fatal("changed snapshot order or grouped unrelated shows")
		}
	}
	check("first", 0, "play")
	first.ResumePosition, third.ResumePosition = 1.25, 5
	check("third", 5, "resume")
	first.LastPlayedAt = "2026-01-02T00:00:00Z"
	check("first", 1.25, "resume")
	first.ResumePosition = 20
	check("first", 0, "resume")
	first.PlaybackCompleted = true
	check("third", 0, "resume")
	if third.ResumePosition != 5 {
		t.Fatal("show resume changed per-part progress")
	}
	first.PlaybackCompleted = false
	missing.LastPlayedAt = "2026-01-02T00:00:00.001Z"
	check("third", 0, "resume")
	third.PlaybackCompleted = true
	check("first", 0, "replay")
	third.LastPlayedAt = "2026-01-02T00:00:01Z"
	check("first", 0, "replay")
	first.Playable, third.Playable = false, false
	check("", 0, "")
}

func TestShowResumeAfterReopenWithMissingMiddlePart(t *testing.T) {
	m, now := metadataFixture(t)
	m.mu.Lock()
	s := m.state.clone()
	m.mu.Unlock()
	s.Recordings[0].StartedAt = timestamp(now.Add(-time.Hour))
	for i, id := range []string{"middle", "last"} {
		part := s.Recordings[0]
		part.ID, part.ParentID, part.Filename = id, "saved", id+".opus"
		part.StartedAt = timestamp(now.Add(time.Duration(i-2) * time.Minute))
		path := filepath.Join(part.Folder, part.Filename)
		if err := os.WriteFile(path, []byte(id), 0600); err != nil {
			t.Fatal(err)
		}
		info, err := os.Stat(path)
		if err != nil {
			t.Fatal(err)
		}
		part.recordIdentity(path, info, CaptureResult{})
		s.Recordings = append(s.Recordings, part)
	}
	m.mu.Lock()
	err := m.commit(s)
	m.mu.Unlock()
	if err != nil {
		t.Fatal(err)
	}
	if err := m.AddBookmark("middle", Bookmark{Name: "Goal", Position: 7}); err != nil {
		t.Fatal(err)
	}
	before := m.Snapshot().Recordings
	AnnotateShowResume(before)
	if before[1].ShowPart != 2 || !before[1].Playable {
		t.Fatal("expected playable middle part before restart", before)
	}
	if err := m.SetPlaybackPosition("middle", 8); err != nil {
		t.Fatal(err)
	}
	if err := m.Close(); err != nil {
		t.Fatal(err)
	}
	if err := os.Remove(filepath.Join(s.Settings.Folder, "middle.opus")); err != nil {
		t.Fatal(err)
	}
	reopened, err := Open(m.config)
	if err != nil {
		t.Fatal(err)
	}
	defer reopened.Close()
	rows := reopened.Snapshot().Recordings
	if rows[1].ShowPart != 0 || rows[1].ShowResumeID != "" {
		t.Fatal("desktop action leaked into the recording index")
	}
	AnnotateShowResume(rows)
	middle := rows[1]
	if middle.ID != "middle" || middle.Playable || middle.ShowResumeID != "last" || middle.ShowResumePosition != 0 || middle.ShowResumeState != "resume" {
		t.Fatalf("did not advance past lost part: %+v", rows)
	}
	if len(middle.Bookmarks) != 1 || middle.Bookmarks[0].Position != 7 || middle.ResumePosition != 8 {
		t.Fatal("lost missing part's progress or bookmark", middle)
	}
	if next := PlayablePartsAfter(rows, "saved"); len(next) != 1 || next[0].ID != "last" {
		t.Fatal("unexpected queue after restart", next)
	}
}

func TestShowPartOrderMatchesQueue(t *testing.T) {
	rows := []Recording{
		{ID: "a", ShowID: "show", Playable: true, StartedAt: "2026-01-01T01:00:00.000002Z"},
		{ID: "c", ShowID: "show", Playable: true, StartedAt: "2026-01-01T01:00:00.000001Z"},
		{ID: "b", ShowID: "show", Playable: true, StartedAt: "2026-01-01T01:00:00.000001Z"},
		{ID: "active", ShowID: "show", Status: "recording", StartedAt: "2026-01-01T01:01:00Z"},
	}
	AnnotateShowResume(rows)
	if rows[2].ShowPart != 1 || rows[3].ShowPart != 4 || rows[3].ShowResumeID != "b" {
		t.Fatal("wrong chronological order", rows)
	}
	if next := PlayablePartsAfter(rows, "b"); len(next) != 2 || next[0].ShowPart != 2 || next[1].ShowPart != 3 {
		t.Fatal("queue diverged from displayed order", next)
	}
}
