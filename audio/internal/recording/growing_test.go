package recording

import (
	"math"
	"os"
	"path/filepath"
	"testing"
	"time"
)

type prefixCapture struct{ CaptureJob }

func (c prefixCapture) GrowingFrames(os.FileInfo) int64 { return 8 * 48000 }

func growingFixture(t *testing.T, m *Manager) Recording {
	t.Helper()
	if err := m.StartNow(m.Snapshot().Revision, rule("live"), time.Hour); err != nil {
		t.Fatal(err)
	}
	row := m.Snapshot().Recordings[0]
	if _, _, err := m.GrowingPath(row.ID); err == nil || row.GrowingFrames != 0 {
		t.Fatal("published missing prefix")
	}
	m.mu.Lock()
	job := m.jobs[row.ID]
	job.capture = prefixCapture{job.capture}
	m.mu.Unlock()
	return row
}

func TestGrowingProgressDoesNotWriteOrDisplaceCapture(t *testing.T) {
	m, _, count := engineFixture(t)
	row := growingFixture(t, m)
	if _, _, err := m.RecordingPath(row.ID); err == nil {
		t.Fatal("normal playback lookup opened active file")
	}
	active, path, err := m.GrowingPath(row.ID)
	if err != nil || path != filepath.Join(row.Folder, row.Filename) || active.Playable || active.GrowingFrames != 8*48000 {
		t.Fatal(active, path, err)
	}
	rev := m.Snapshot().Revision
	persist := m.persist
	m.persist = func(string, diskState) error { t.Fatal("listening invoked persistence"); return nil }
	for _, seconds := range []float64{math.NaN(), math.Inf(1), -1} {
		if m.SetGrowingProgress(row.ID, seconds) == nil {
			t.Fatal("accepted invalid checkpoint")
		}
	}
	if err := m.SetGrowingProgress(row.ID, 12); err != nil {
		t.Fatal(err)
	}
	snap := m.Snapshot()
	got := snap.Recordings[0]
	if *count != 1 || snap.Revision != rev || got.Playable || got.GrowingFrames != 8*48000 || got.ResumePosition != 8 || got.LastPlayedAt == "" {
		t.Fatal(snap)
	}
	m.persist = persist
	if err := m.ExtendRecording(rev, row.ID, 15); err != nil {
		t.Fatal(err)
	}
	if disk, err := loadState(m.path); err != nil || disk.Recordings[0].ResumePosition != 0 || disk.Recordings[0].GrowingFrames != 0 {
		t.Fatal(disk, err)
	}
	if err := m.StopRecording(m.Snapshot().Revision, row.ID); err != nil {
		t.Fatal(err)
	}
	waitFinished(t, m)
	final, path, err := m.GrowingPath(row.ID)
	if err != nil || filepath.Ext(path) != ".opus" || final.DurationSeconds != 5 || final.ResumePosition != 5 || final.GrowingFrames != 0 {
		t.Fatal(final, path, err)
	}
	if disk, err := loadState(m.path); err != nil || disk.Recordings[0].ResumePosition != 5 {
		t.Fatal(disk, err)
	}
	if err := m.SetGrowingProgress(row.ID, 4); err != nil || m.Snapshot().Recordings[0].ResumePosition != 4 {
		t.Fatal("late checkpoint", err)
	}
}

func TestGrowingPathRejectsUnsafeAudio(t *testing.T) {
	m, _, _ := engineFixture(t)
	row := growingFixture(t, m)
	path := filepath.Join(row.Folder, row.Filename)
	if err := os.Rename(path, path+".original"); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(path+".original", path); err != nil {
		t.Skip(err)
	}
	if _, _, err := m.GrowingPath(row.ID); err == nil || m.Snapshot().Recordings[0].GrowingFrames != 0 {
		t.Fatal("exposed unsafe active file")
	}
	if m.AddBookmark(row.ID, Bookmark{Name: "Unsafe", Position: 1}) == nil {
		t.Fatal("bookmarked unsafe active file")
	}
}

func TestGrowingBookmarksSurviveFinalization(t *testing.T) {
	m, _, starts := engineFixture(t)
	row := growingFixture(t, m)
	rev := m.Snapshot().Revision
	for _, seconds := range []float64{math.NaN(), math.Inf(1), -1, 8 + 1.0/48000} {
		if m.AddBookmark(row.ID, Bookmark{Name: "Invalid", Position: seconds}) == nil {
			t.Fatalf("accepted bookmark at %v", seconds)
		}
	}
	if m.Snapshot().Revision != rev {
		t.Fatal("invalid bookmarks changed the index")
	}
	for _, mark := range []Bookmark{{Name: "Edge", Position: 8}, {Name: "Earlier", Position: 1.125}} {
		if err := m.AddBookmark(row.ID, mark); err != nil {
			t.Fatal(err)
		}
	}
	disk, err := loadState(m.path)
	if err != nil {
		t.Fatal(err)
	}
	active := disk.Recordings[0]
	if len(active.Bookmarks) != 2 || active.Bookmarks[0].Position != 1.125 || active.Bookmarks[1].Position != 8 ||
		active.GrowingFrames != 0 || active.Status != "recording" || *starts != 1 {
		t.Fatal(active)
	}
	if err := m.StopRecording(m.Snapshot().Revision, row.ID); err != nil {
		t.Fatal(err)
	}
	waitFinished(t, m)
	disk, err = loadState(m.path)
	if err != nil {
		t.Fatal(err)
	}
	final := disk.Recordings[0]
	if len(final.Bookmarks) != 2 || final.Bookmarks[0] != active.Bookmarks[0] ||
		final.Bookmarks[1].ID != active.Bookmarks[1].ID || final.Bookmarks[1].Position != 5 || final.Status != "partial" {
		t.Fatal(final)
	}
}
