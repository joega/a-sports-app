package recording

import (
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestLocateClipVerifiesAudioAndPreservesSource(t *testing.T) {
	m, now := metadataFixture(t)
	dir := t.TempDir()
	original := filepath.Join(dir, "quote.opus")
	if err := os.WriteFile(original, []byte("clip audio"), 0600); err != nil {
		t.Fatal(err)
	}
	if err := m.AddClip(Clip{Title: "Quote", Path: original, DurationSeconds: 4, StationName: "Station",
		SourceRecordingID: "saved", SourceTitle: "Show", SourceStart: 16}); err != nil {
		t.Fatal(err)
	}
	snapshot := m.Snapshot()
	id := snapshot.Clips[0].ID
	before, err := m.ClipPath(id)
	if err != nil || before.AudioSHA256 == "" {
		t.Fatalf("new clip has no audio fingerprint: %v", err)
	}
	moved := filepath.Join(dir, "moved quote.opus")
	if err := os.Rename(original, moved); err != nil {
		t.Fatal(err)
	}
	newMtime := now.Add(-time.Hour)
	if err := os.Chtimes(moved, newMtime, newMtime); err != nil {
		t.Fatal(err)
	}
	missing := m.Snapshot().Clips[0]
	if missing.Playable || !missing.CanLocate || missing.AudioSHA256 != "" || missing.Path != "" {
		t.Fatalf("wrong Library actions or private metadata for a moved clip: %+v", missing)
	}
	wrong := filepath.Join(dir, "wrong.opus")
	if err := os.WriteFile(wrong, []byte("fake audio"), 0600); err != nil {
		t.Fatal(err)
	}
	if err := m.LocateClip(snapshot.Revision, id, wrong); !errors.Is(err, errClipMismatch) {
		t.Fatalf("same-size file returned %v instead of an audio mismatch", err)
	}
	link := filepath.Join(dir, "link.opus")
	if err := os.Symlink(moved, link); err != nil {
		t.Fatal(err)
	}
	if err := m.LocateClip(snapshot.Revision, id, link); err == nil || m.Snapshot().Clips[0].Playable {
		t.Fatal("an invalid replacement changed the saved clip")
	}
	if err := m.LocateClip(snapshot.Revision, id, moved); err != nil {
		t.Fatal(err)
	}
	before.Path, before.ModifiedAt = moved, newMtime.Format(time.RFC3339Nano)
	if err := m.Close(); err != nil {
		t.Fatal(err)
	}
	reopened, err := Open(m.config)
	if err != nil {
		t.Fatal(err)
	}
	defer reopened.Close()
	got, err := reopened.ClipPath(id)
	if err != nil || got != before || !reopened.Snapshot().Clips[0].Playable {
		t.Fatalf("relink or source changed after restarting: %+v %v", got, err)
	}
}

func TestClipAndBookmarkMetadataSurviveMissingSource(t *testing.T) {
	m, _ := metadataFixture(t)
	path := filepath.Join(t.TempDir(), "quote.opus")
	if err := os.WriteFile(path, []byte("clip audio"), 0600); err != nil {
		t.Fatal(err)
	}
	if err := m.AddClip(Clip{Title: "Quote", Path: path, DurationSeconds: 4, SourceRecordingID: "saved", SourceStart: 16}); err != nil {
		t.Fatal(err)
	}
	if err := m.AddBookmark("saved", Bookmark{Name: "  Quote begins  ", Position: 16}); err != nil {
		t.Fatal(err)
	}
	if err := m.AddBookmark("saved", Bookmark{Name: "Invalid", Position: 61}); err == nil {
		t.Fatal("accepted bookmark outside the recording")
	}
	s := m.Snapshot()
	if len(s.Clips) != 1 || !s.Clips[0].Playable || len(s.Recordings[0].Bookmarks) != 1 || s.Recordings[0].Bookmarks[0].Name != "Quote begins" {
		t.Fatalf("missing new Library metadata: %+v", s)
	}
	stored, err := loadState(m.path)
	if err != nil || len(stored.Clips) != 1 || stored.Clips[0].Path != path || len(stored.Recordings[0].Bookmarks) != 1 || stored.Recordings[0].Bookmarks[0].Position != 16 {
		t.Fatalf("Library index was not durable: %v", err)
	}
	clipID, mark := s.Clips[0].ID, s.Recordings[0].Bookmarks[0]
	if err := m.RemoveBookmark(s.Revision, "saved", mark.ID); err != nil {
		t.Fatal(err)
	}
	if len(m.Snapshot().Recordings[0].Bookmarks) != 0 {
		t.Fatal("bookmark was not removed")
	}
	if err := m.DeleteRecording(m.Snapshot().Revision, "saved"); err != nil {
		t.Fatal(err)
	}
	if clip, err := m.ClipPath(clipID); err != nil || clip.SourceRecordingID != "saved" {
		t.Fatalf("clip lost after deleting its source: %+v %v", clip, err)
	}
	if err := os.WriteFile(path, []byte("replacement audio"), 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := m.ClipPath(clipID); err == nil || m.Snapshot().Clips[0].Playable {
		t.Fatal("replaced clip was treated as original audio")
	}
	if err := m.RemoveClip(m.Snapshot().Revision, clipID); err != nil {
		t.Fatal(err)
	}
	if audio, err := os.ReadFile(path); err != nil || string(audio) != "replacement audio" {
		t.Fatal("removing a clip entry altered the exported file", err)
	}
}

func TestEditClipTitleAndRelinkAtomically(t *testing.T) {
	m, _ := metadataFixture(t)
	dir := t.TempDir()
	original := filepath.Join(dir, "quote.opus")
	moved := filepath.Join(dir, "moved.opus")
	wrong := filepath.Join(dir, "wrong.opus")
	for path, audio := range map[string]string{original: "clip audio", wrong: "fake audio"} {
		if err := os.WriteFile(path, []byte(audio), 0600); err != nil {
			t.Fatal(err)
		}
	}
	if err := m.AddClip(Clip{Title: "Quote", Path: original, DurationSeconds: 4, StationName: "Station",
		SourceRecordingID: "saved", SourceTitle: "Show", SourceStart: 16}); err != nil {
		t.Fatal(err)
	}
	s := m.Snapshot()
	id := s.Clips[0].ID
	want, err := m.ClipPath(id)
	if err != nil {
		t.Fatal(err)
	}
	edit := func(title, path string) error {
		return m.editClip(s.Revision, id, &title, path)
	}
	for _, bad := range []string{" ", "bad\nname", strings.Repeat("é", 129)} {
		if err := edit(bad, ""); err == nil {
			t.Fatalf("accepted title %q", bad)
		}
	}
	if err := os.Rename(original, moved); err != nil {
		t.Fatal(err)
	}
	if err := edit("Changed", wrong); !errors.Is(err, errClipMismatch) || m.Snapshot().Clips[0].Title != want.Title {
		t.Fatal("bad replacement changed the title", err)
	}
	if err := edit("  Café 電台  ", ""); err != nil {
		t.Fatal(err)
	}
	s.Revision--
	if err := edit("Stale", ""); err == nil {
		t.Fatal("accepted stale revision")
	}
	s = m.Snapshot()
	if s.Clips[0].Title != "Café 電台" || s.Clips[0].Playable {
		t.Fatal("bad missing clip", s.Clips)
	}
	if err := edit("Reconnected", moved); err != nil {
		t.Fatal(err)
	}
	if err := m.Close(); err != nil {
		t.Fatal(err)
	}
	reopened, err := Open(m.config)
	if err != nil {
		t.Fatal(err)
	}
	defer reopened.Close()
	want.Title, want.Path = "Reconnected", moved
	if got, err := reopened.ClipPath(id); err != nil || got != want {
		t.Fatalf("unexpected persisted edit: %+v %v", got, err)
	}
}

func metadataFixture(t *testing.T) (*Manager, *time.Time) {
	t.Helper()
	m, now, _ := engineFixture(t)
	saveRule(t, m, rule("weekly"))
	folder := m.state.Settings.Folder
	if err := os.MkdirAll(folder, 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(folder, "saved.opus"), []byte("retained audio"), 0600); err != nil {
		t.Fatal(err)
	}
	m.mu.Lock()
	s := m.state.clone()
	s.Recordings = []entry{{Recording: Recording{ID: "saved", ScheduleID: "weekly", StationID: "station", StationName: "Station", Label: "Show", Status: "complete", PlannedStart: timestamp(now.Add(-time.Hour)), PlannedEnd: timestamp(*now), Folder: folder, Filename: "saved.opus", DurationSeconds: 60, ResumePosition: 12}, Occurrence: "weekly:2026-01-05"}}
	path := filepath.Join(folder, "saved.opus")
	info, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	s.Recordings[0].recordIdentity(path, info, CaptureResult{})
	if err := m.commit(s); err != nil {
		t.Fatal(err)
	}
	m.mu.Unlock()
	return m, now
}

func TestRecordingRelinkAndSafeRemoval(t *testing.T) {
	m, _ := metadataFixture(t)
	s := m.Snapshot()
	if other, err := Open(m.config); !errors.Is(err, ErrRecorderOwned) {
		if other != nil {
			other.Close()
		}
		t.Fatalf("second manager opened same library: %v", err)
	}
	if err := m.RenameRecording(s.Revision, "saved", "  Playoff game  "); err != nil {
		t.Fatal(err)
	}
	if err := m.RemoveRecording(s.Revision, "saved"); err == nil {
		t.Fatal("stale removal accepted")
	}
	original, path, err := m.RecordingPath("saved")
	if err != nil || original.Label != "Playoff game" || filepath.Base(path) != "saved.opus" {
		t.Fatal(original, path, err)
	}
	moved := filepath.Join(t.TempDir(), original.Filename)
	if err := os.Rename(path, moved); err != nil {
		t.Fatal(err)
	}
	wrong := filepath.Join(t.TempDir(), original.Filename)
	if err := os.WriteFile(wrong, []byte("impostor audio"), 0600); err != nil {
		t.Fatal(err)
	}
	rev := m.Snapshot().Revision
	if err := m.LocateRecording(rev, "saved", wrong); err == nil {
		t.Fatal("same length replacement accepted")
	}
	if err := m.LocateRecording(rev, "saved", moved); err != nil {
		t.Fatal(err)
	}
	if err := m.Close(); err != nil {
		t.Fatal(err)
	}
	reopened, err := Open(m.config)
	if err != nil {
		t.Fatal(err)
	}
	defer reopened.Close()
	r, got, err := reopened.RecordingPath("saved")
	if err != nil || got != moved || r.ResumePosition != 12 || r.Label != original.Label {
		t.Fatal(r, got, err)
	}
	if err := reopened.RemoveRecording(reopened.Snapshot().Revision, "saved"); err != nil {
		t.Fatal(err)
	}
	if data, err := os.ReadFile(moved); err != nil || string(data) != "retained audio" {
		t.Fatalf("remove modified audio: %q, %v", data, err)
	}
}

func TestDeleteChecksContentAndNeverRetriesAfterRestart(t *testing.T) {
	m, _ := metadataFixture(t)
	_, path, err := m.RecordingPath("saved")
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte("impostor audio"), 0600); err != nil {
		t.Fatal(err)
	}
	if err := m.DeleteRecording(m.Snapshot().Revision, "saved"); err == nil {
		t.Fatal("deleted a replacement")
	}
	if err := m.Close(); err != nil {
		t.Fatal(err)
	}
	state, err := loadState(m.path)
	if err != nil {
		t.Fatal(err)
	}
	state.Recordings[0].Deleting = true
	if err := persistState(m.path, state); err != nil {
		t.Fatal(err)
	}
	reopened, err := Open(m.config)
	if err != nil {
		t.Fatal(err)
	}
	defer reopened.Close()
	if got, err := os.ReadFile(path); err != nil || string(got) != "impostor audio" {
		t.Fatalf("restart altered replacement: %q %v", got, err)
	}
	if len(reopened.Snapshot().Recordings) != 1 || reopened.state.Recordings[0].Deleting {
		t.Fatal("deletion remained pending")
	}
}

func TestClipDeleteVerifiesContents(t *testing.T) {
	m, _, _ := engineFixture(t)
	path := filepath.Join(t.TempDir(), "quote.opus")
	write := func(audio string) {
		t.Helper()
		if err := os.WriteFile(path, []byte(audio), 0600); err != nil {
			t.Fatal(err)
		}
	}
	write("clip audio")
	if err := m.AddClip(Clip{Title: "Quote", Path: path, DurationSeconds: 2}); err != nil {
		t.Fatal(err)
	}
	s := m.Snapshot()
	id := s.Clips[0].ID
	if err := m.RenameClip(s.Revision, id, "Replay"); err != nil {
		t.Fatal(err)
	}
	if err := m.DeleteClip(s.Revision, id); err == nil {
		t.Fatal("stale clip deletion accepted")
	}
	write("fake audio")
	rev := m.Snapshot().Revision
	if err := m.DeleteClip(rev, id); err == nil {
		t.Fatal("deleted a different clip")
	}
	if raw, err := os.ReadFile(path); err != nil || string(raw) != "fake audio" {
		t.Fatal(string(raw), err)
	}
	write("clip audio")
	if err := m.DeleteClip(rev, id); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(path); !os.IsNotExist(err) || len(m.Snapshot().Clips) != 0 {
		t.Fatal("clip deletion did not remove file and entry")
	}
}
