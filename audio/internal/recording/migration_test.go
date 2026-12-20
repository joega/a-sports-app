package recording

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func migrationWrite(t *testing.T, path string, data []byte) {
	t.Helper()
	if err := os.WriteFile(path, data, 0600); err != nil {
		t.Fatal(err)
	}
}

func migrationFixture(t *testing.T, label string) string {
	t.Helper()
	dir := t.TempDir()
	s := emptyMigrationState(dir)
	s.Version = 1
	now := time.Date(2026, 1, 5, 10, 0, 0, 0, time.UTC)
	s.Cursor = timestamp(now)
	station := "user-" + strings.Repeat("a", 32)
	weekly := rule("weekly")
	weekly.StationID = station
	s.Schedules = []Schedule{weekly}
	s.RuleFrom["weekly"] = s.Cursor
	for _, id := range []string{"first", "second"} {
		r := entry{Recording: Recording{ID: id, ScheduleID: "weekly", StationID: station, StationName: "Radio", Label: label, PlannedStart: s.Cursor, PlannedEnd: timestamp(now.Add(time.Hour)), Status: "complete", Folder: dir, Filename: id + ".opus", DurationSeconds: 60, ResumePosition: 12, Bytes: int64(len(id))}, Occurrence: "weekly:2026-01-05"}
		if id == "second" {
			r.ParentID = "first"
			r.Resume = true
			r.StreamURL = weekly.StreamURL
		}
		migrationWrite(t, filepath.Join(dir, r.Filename), []byte(id))
		s.Recordings = append(s.Recordings, r)
	}
	if err := persistState(filepath.Join(dir, "recordings.json"), s); err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(dir, "example.opus")
	migrationWrite(t, path, []byte("clip"))
	info, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	clip := Clip{ID: "highlight", Title: "Highlight", Path: path, CreatedAt: s.Cursor, ModifiedAt: timestamp(info.ModTime()), DurationSeconds: 4, Bytes: 4, StationName: "Radio", SourceRecordingID: "second", SourceStart: 16}
	raw, err := json.Marshal(map[string]any{"version": 1, "clips": []Clip{clip}, "bookmarks": map[string][]Bookmark{"second": {{ID: "mark", Name: "Start", Position: 11}}}})
	if err != nil {
		t.Fatal(err)
	}
	migrationWrite(t, filepath.Join(dir, "library.json"), raw)
	return dir
}

func TestMigrationSplitLibraryAndIndependentBackups(t *testing.T) {
	dir := migrationFixture(t, "Program")
	p, err := InspectMigration([]string{dir})
	if err != nil {
		t.Fatal(err)
	}
	r := p.Report
	if r.Schedules != 1 || r.Recordings != 2 || r.Clips != 1 || r.Bookmarks != 1 || r.Available != 3 || r.Bytes != 15 || r.BackupBytes != 15 {
		t.Fatalf("unexpected report %+v", r)
	}
	checked := 0
	if err := p.CheckAudio(func(path string, seconds float64) error {
		if filepath.Dir(path) != dir || seconds <= 0 {
			t.Fatal("unexpected audio")
		}
		checked++
		return nil
	}); err != nil || checked != 3 {
		t.Fatal("playback callback", err, checked)
	}
	root := t.TempDir()
	stage, final, backup := filepath.Join(root, "temp"), filepath.Join(root, "final"), filepath.Join(root, "backup")
	if err := p.Stage(stage, dir); err == nil {
		t.Fatal("accepted the source as the final library")
	}
	if err := p.Backup(filepath.Join(dir, "backup")); err == nil {
		t.Fatal("wrote a backup inside the source library")
	}
	if err := p.Backup(backup); err != nil {
		t.Fatal(err)
	}
	if err := p.Stage(stage, final); err != nil {
		t.Fatal(err)
	}
	if err := os.Rename(stage, final); err != nil {
		t.Fatal(err)
	}
	if err := p.VerifyStaged(final); err != nil {
		t.Fatal(err)
	}
	raw, err := os.ReadFile(filepath.Join(final, "recordings.json"))
	if err != nil || bytes.Contains(raw, []byte(dir)) {
		t.Fatal("original path in staged index", err)
	}
	s, err := decodeState(raw)
	if err != nil {
		t.Fatal(err)
	}
	part := s.Recordings[1]
	if part.ParentID != "first" || part.Resume || len(part.Bookmarks) != 1 || part.Bookmarks[0].Name != "Start" || part.ResumePosition != 12 || s.Schedules[0].Enabled || !strings.HasPrefix(part.StationID, "custom-user-") || part.StationID != s.Schedules[0].StationID || s.Clips[0].SourceRecordingID != "second" || !s.Clips[0].audioAvailable() {
		t.Fatal("metadata did not survive staging")
	}
	repeat, err := InspectMigration([]string{final, dir})
	if err != nil || repeat.Report.Duplicates != 4 || repeat.Report.Conflicts != 0 {
		t.Fatalf("repeat %+v %v", repeat, err)
	}
	migrationWrite(t, filepath.Join(final, "recordings", "first.opus"), []byte("other"))
	if p.VerifyStaged(final) == nil {
		t.Fatal("accepted changed copy")
	}
	for _, path := range []string{filepath.Join(dir, "first.opus"), filepath.Join(backup, "0", "recordings", "first.opus")} {
		raw, err := os.ReadFile(path)
		if err != nil || string(raw) != "first" {
			t.Fatal("source or backup not independent", err)
		}
	}
}

func TestMigrationConflictAndChanges(t *testing.T) {
	a, b := migrationFixture(t, "Winner"), migrationFixture(t, "Other")
	p, err := InspectMigration([]string{a, b})
	if err != nil {
		t.Fatal(err)
	}
	if p.Report.Conflicts < 2 || p.Report.Duplicates < 1 || p.Report.BackupBytes != 30 || p.Report.Bytes != 15 || p.state.Recordings[0].Label != "Winner" {
		t.Fatal(p.Report)
	}
	backup := filepath.Join(t.TempDir(), "backup")
	if err := p.Backup(backup); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(filepath.Join(backup, "1", "recordings", "first.opus")); err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(a, "recordings.json")
	s, err := loadState(path)
	if err != nil {
		t.Fatal(err)
	}
	s.Revision++
	s.Cursor = timestamp(time.Now())
	if err := persistState(path, s); err != nil {
		t.Fatal(err)
	}
	if err := p.Verify(); err != nil {
		t.Fatal(err)
	}
	s.Recordings[0].ResumePosition = 13
	if err := persistState(path, s); err != nil {
		t.Fatal(err)
	}
	if p.Verify() == nil {
		t.Fatal("accepted changed progress")
	}
	s.Recordings[0].Status = "recording"
	s.Recordings[0].StreamURL = rule("weekly").StreamURL
	if err := persistState(path, s); err != nil {
		t.Fatal(err)
	}
	if _, err := InspectMigration([]string{a}); err == nil {
		t.Fatal("accepted active job")
	}
}

func TestMigrationUnavailableAndUnsafe(t *testing.T) {
	dir := migrationFixture(t, "Program")
	p, err := InspectMigration([]string{dir})
	if err != nil {
		t.Fatal(err)
	}
	migrationWrite(t, filepath.Join(dir, "first.opus"), []byte("other"))
	if p.Verify() == nil {
		t.Fatal("accepted changed same-size recording")
	}
	if err := os.Remove(filepath.Join(dir, "first.opus")); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(filepath.Join(dir, "second.opus"), filepath.Join(dir, "first.opus")); err != nil {
		t.Fatal(err)
	}
	if err := os.Remove(filepath.Join(dir, "example.opus")); err != nil {
		t.Fatal(err)
	}
	p, err = InspectMigration([]string{dir})
	if err != nil {
		t.Fatal(err)
	}
	if p.Report.Unavailable != 2 || p.Report.Available != 1 || p.Report.Bytes != 6 {
		t.Fatal(p.Report)
	}
	dest := filepath.Join(t.TempDir(), "new")
	if err := p.Stage(dest, dest); err != nil {
		t.Fatal(err)
	}
	if err := p.Stage(dest, dest); err == nil {
		t.Fatal("overwrote populated stage")
	}
	s, err := loadState(filepath.Join(dest, "recordings.json"))
	if err != nil || s.Recordings[0].Status != "missing" || s.Clips[0].audioAvailable() || s.Clips[0].SourceRecordingID != "second" {
		t.Fatal("missing metadata lost", err)
	}
	migrationWrite(t, filepath.Join(dir, "library-restore.json"), []byte("{}"))
	if _, err := InspectMigration([]string{dir}); err == nil {
		t.Fatal("accepted unfinished restore")
	}
}

func TestMigrationEmpty(t *testing.T) {
	dir := t.TempDir()
	migrationWrite(t, filepath.Join(dir, "library.json"), []byte(`{"version":1}`))
	for _, dirs := range [][]string{nil, {dir}} {
		p, err := InspectMigration(dirs)
		if err != nil {
			t.Fatal(err)
		}
		dest := filepath.Join(t.TempDir(), "new")
		if err := p.Stage(dest, dest); err != nil {
			t.Fatal(err)
		}
		if err := p.VerifyStaged(dest); err != nil {
			t.Fatal(err)
		}
	}
}

func TestVerifyMigrationBackup(t *testing.T) {
	source := migrationFixture(t, "Program")
	if err := os.Remove(filepath.Join(source, "second.opus")); err != nil {
		t.Fatal(err)
	}
	p, err := InspectMigration([]string{source})
	if err != nil {
		t.Fatal(err)
	}
	dir := filepath.Join(t.TempDir(), "backup")
	if err = p.Backup(dir); err != nil {
		t.Fatal(err)
	}
	// The originals disappear after migration. One file was already unavailable.
	if err = os.Rename(source, source+"-moved"); err != nil {
		t.Fatal(err)
	}
	if err = VerifyMigrationBackup(dir); err != nil {
		t.Fatal(err)
	}
	manifest := filepath.Join(dir, "manifest.json")
	original := p.media[0]
	for _, path := range []string{"../first.opus", original.Original, "0/../0/recordings/first.opus", "0/recordings/first.opus/extra", ""} {
		bad := original
		bad.Backup = path
		raw, err := json.Marshal([]migrationMedia{bad})
		if err != nil {
			t.Fatal(err)
		}
		migrationWrite(t, manifest, raw)
		if VerifyMigrationBackup(dir) == nil {
			t.Fatal("accepted invalid path", path)
		}
	}
	for _, raw := range []string{"null {}", "[{}]", "[null]", "{}"} {
		migrationWrite(t, manifest, []byte(raw))
		if VerifyMigrationBackup(dir) == nil {
			t.Fatal("accepted invalid manifest", raw)
		}
	}
	raw, err := json.Marshal(p.media)
	if err != nil {
		t.Fatal(err)
	}
	migrationWrite(t, manifest, raw)
	path := filepath.Join(dir, original.Backup)
	migrationWrite(t, path, []byte("other"))
	if VerifyMigrationBackup(dir) == nil {
		t.Fatal("accepted same-size corruption")
	}
	if err = os.Remove(path); err != nil {
		t.Fatal(err)
	}
	if VerifyMigrationBackup(dir) == nil {
		t.Fatal("accepted missing backup")
	}
	migrationWrite(t, path+".real", []byte("first"))
	if err = os.Symlink(filepath.Base(path)+".real", path); err != nil {
		t.Fatal(err)
	}
	if VerifyMigrationBackup(dir) == nil {
		t.Fatal("accepted symlink to an audio file inside backup")
	}
	if err = os.Remove(path); err != nil {
		t.Fatal(err)
	}
	if err = os.Rename(path+".real", path); err != nil {
		t.Fatal(err)
	}
	if err = VerifyMigrationBackup(dir); err != nil {
		t.Fatal(err)
	}
	if err = os.Rename(filepath.Dir(path), filepath.Join(dir, "0", "real")); err != nil {
		t.Fatal(err)
	}
	if err = os.Symlink("real", filepath.Dir(path)); err != nil {
		t.Fatal(err)
	}
	if VerifyMigrationBackup(dir) == nil {
		t.Fatal("accepted symlink to a directory inside backup")
	}
}

func TestVerifyMigrationBackupEmpty(t *testing.T) {
	p, err := InspectMigration(nil)
	if err != nil {
		t.Fatal(err)
	}
	dir := filepath.Join(t.TempDir(), "backup")
	if err = p.Backup(dir); err != nil {
		t.Fatal(err)
	}
	if err = VerifyMigrationBackup(dir); err != nil {
		t.Fatal(err)
	}
}

func TestMigrationRejectsLinkedIndexes(t *testing.T) {
	for _, name := range []string{"library.json", "recordings.json"} {
		dir := migrationFixture(t, "Program")
		path := filepath.Join(dir, name)
		if err := os.Rename(path, path+".real"); err != nil {
			t.Fatal(err)
		}
		if err := os.Symlink(name+".real", path); err != nil {
			t.Fatal(err)
		}
		if _, err := InspectMigration([]string{dir}); err == nil {
			t.Fatal("accepted linked", name)
		}
	}
}
