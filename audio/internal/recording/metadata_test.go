package recording

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"testing"
	"time"
)

func metadataBackupFixture(t *testing.T) (*Manager, *time.Time, string) {
	t.Helper()
	m, now := metadataFixture(t)
	export := filepath.Join(t.TempDir(), "export.json")
	if err := m.MetadataExport(export); err != nil {
		t.Fatal(err)
	}
	return m, now, export
}

func TestMetadataRestorePreviewsFilesKeepsNewerAndNeverReplays(t *testing.T) {
	m, now, export := metadataBackupFixture(t)
	// The snapshot includes a capture retry in an already completed occurrence.
	raw, _ := os.ReadFile(export)
	s, envelope, err := decodeMetadata(raw)
	if err != nil {
		t.Fatal(err)
	}
	s.Recordings[0].Status, s.Recordings[0].Resume, s.Recordings[0].StreamURL = "recording", true, "https://example.test/live"
	envelope.Index = mustMetadataJSON(s)
	envelope.SHA256 = metadataDigest(envelope.Index)
	if err := os.WriteFile(export, mustMetadataJSON(envelope), 0600); err != nil {
		t.Fatal(err)
	}
	m.mu.Lock()
	current := m.state.clone()
	newer := current.Recordings[0]
	newer.ID, newer.Filename = "newer", "newer.opus"
	current.Recordings = append(current.Recordings, newer)
	if err := m.commit(current); err != nil {
		t.Fatal(err)
	}
	m.mu.Unlock()
	before, _ := os.ReadFile(m.path)
	audio, _ := os.ReadFile(filepath.Join(m.state.Settings.Folder, "saved.opus"))
	if err := m.MetadataPreview(export, ""); err != nil {
		t.Fatal(err)
	}
	preview := m.Snapshot().Metadata.Preview
	if preview == nil || preview.Schedules != 1 || preview.Recordings != 2 || preview.RetainedNewer != 1 || preview.AvailableAudio != 1 || preview.UnavailableAudio != 1 {
		t.Fatal(preview)
	}
	afterPreview, _ := os.ReadFile(m.path)
	if !bytes.Equal(before, afterPreview) {
		t.Fatal("preview changed current metadata")
	}
	if err := m.MetadataRestore(preview.Token); err != nil {
		t.Fatal(err)
	}
	got, err := loadState(m.path)
	if err != nil {
		t.Fatal(err)
	}
	if got.Schedules[0].Enabled || got.Recordings[0].Resume || got.Recordings[0].Status != "complete" || parseTime(got.Cursor) != *now {
		t.Fatal("restore retained runnable work", got)
	}
	if got.Recordings[0].ResumePosition != 12 || len(got.Recordings) != 2 {
		t.Fatal("bookmarks or newer rows lost", got)
	}
	*now = now.Add(2 * time.Hour)
	tick(m)
	if len(m.jobs) != 0 {
		t.Fatal("restore silently started a capture")
	}
	afterAudio, _ := os.ReadFile(filepath.Join(m.state.Settings.Folder, "saved.opus"))
	if !bytes.Equal(audio, afterAudio) {
		t.Fatal("restore changed audio")
	}
	preserved := false
	files, _ := os.ReadDir(filepath.Join(filepath.Dir(m.path), "metadata-backups"))
	for _, f := range files {
		if strings.HasPrefix(f.Name(), "original-") {
			raw, _ := os.ReadFile(filepath.Join(filepath.Dir(m.path), "metadata-backups", f.Name()))
			preserved = preserved || bytes.Equal(raw, before)
		}
	}
	if !preserved {
		t.Fatal("exact pre-restore index was not preserved")
	}
	if err := m.MetadataRestore(preview.Token); err == nil {
		t.Fatal("restore token was reusable")
	}
}

func TestMetadataCorruptIndexRecoveryAndFormatProtection(t *testing.T) {
	m, _, export := metadataBackupFixture(t)
	if err := m.Close(); err != nil {
		t.Fatal(err)
	}
	corrupt := []byte("{damaged index\n")
	if err := os.WriteFile(m.path, corrupt, 0600); err != nil {
		t.Fatal(err)
	}
	reopened, err := Open(m.config)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = reopened.Close() })
	if !reopened.readOnly || len(reopened.Snapshot().Metadata.Backups) == 0 {
		t.Fatal("damaged index lost backup recovery")
	}
	if err = reopened.MetadataPreview(export, ""); err != nil {
		t.Fatal(err)
	}
	if err = reopened.MetadataRestore(reopened.Snapshot().Metadata.Preview.Token); err != nil {
		t.Fatal(err)
	}
	if reopened.readOnly || len(reopened.state.Schedules) != 1 || reopened.state.Schedules[0].Enabled {
		t.Fatal("damaged index was not safely restored")
	}
	files, _ := os.ReadDir(filepath.Join(filepath.Dir(m.path), "metadata-backups"))
	preserved := false
	for _, f := range files {
		if strings.HasPrefix(f.Name(), "original-") {
			raw, _ := os.ReadFile(filepath.Join(filepath.Dir(m.path), "metadata-backups", f.Name()))
			preserved = preserved || bytes.Equal(raw, corrupt)
		}
	}
	if !preserved {
		t.Fatal("damaged original was overwritten without preservation")
	}
	// Simulate a future format writer: persistState must protect the old bytes
	// before the format change even when the running reader cannot decode it.
	prior, _ := os.ReadFile(reopened.path)
	next := reopened.state.clone()
	next.Version = libraryIndexVersion + 1
	if err = persistState(reopened.path, next); err != nil {
		t.Fatal(err)
	}
	preserved = false
	files, _ = os.ReadDir(filepath.Join(filepath.Dir(m.path), "metadata-backups"))
	for _, f := range files {
		if strings.HasPrefix(f.Name(), "original-") {
			raw, _ := os.ReadFile(filepath.Join(filepath.Dir(m.path), "metadata-backups", f.Name()))
			preserved = preserved || bytes.Equal(raw, prior)
		}
	}
	if !preserved {
		t.Fatal("format change lost the original index")
	}
	// Put the supported state back so normal fixture shutdown stays meaningful.
	if err = persistState(reopened.path, reopened.state); err != nil {
		t.Fatal(err)
	}
}

func TestMetadataRetentionAndExportSafety(t *testing.T) {
	m, now, export := metadataBackupFixture(t)
	for i := 0; i < metadataKeep+4; i++ {
		*now = now.Add(time.Second)
		if err := m.MetadataBackup(); err != nil {
			t.Fatal(err)
		}
	}
	if got := len(m.Snapshot().Metadata.Backups); got != metadataKeep {
		t.Fatal("unbounded snapshots", got)
	}
	*now = now.Add(-48 * time.Hour)
	if err := m.MetadataBackup(); err != nil {
		t.Fatal(err)
	}
	if m.Snapshot().Metadata.Backups[0].CreatedAt != now.UTC().Format(time.RFC3339Nano) {
		t.Fatal("clock rollback discarded the newly created snapshot")
	}
	root := filepath.Join(filepath.Dir(m.path), "metadata-backups")
	for _, b := range m.Snapshot().Metadata.Backups {
		p := filepath.Join(root, b.ID)
		info, _ := os.Stat(p)
		if runtime.GOOS != "windows" && info.Mode().Perm() != 0600 {
			t.Fatal("public metadata backup")
		}
		raw, err := readMetadataFile(p, metadataLimit)
		if err != nil {
			t.Fatal(err)
		}
		if _, _, err := decodeMetadata(raw); err != nil {
			t.Fatal(err)
		}
	}
	if err := m.MetadataExport(export); err == nil {
		t.Fatal("export overwrote existing file")
	}
	victim := filepath.Join(t.TempDir(), "private.json")
	if err := os.WriteFile(victim, []byte("must survive"), 0600); err != nil {
		t.Fatal(err)
	}
	link := filepath.Join(t.TempDir(), "export.json")
	makeLink := os.Symlink
	// Windows developer mode or elevated privileges are required for symlinks.
	if runtime.GOOS == "windows" {
		makeLink = os.Link
	}
	if err := makeLink(victim, link); err != nil {
		t.Fatal(err)
	}
	if err := m.MetadataExport(link); err == nil {
		t.Fatal("export followed symlink")
	}
	raw, _ := os.ReadFile(victim)
	if string(raw) != "must survive" {
		t.Fatal("export damaged symlink target")
	}
	backup := m.Snapshot().Metadata.Backups[0]
	path := filepath.Join(root, backup.ID)
	if err := os.WriteFile(path, []byte("edited backup"), 0600); err != nil {
		t.Fatal(err)
	}
	for i := 0; i < metadataKeep+2; i++ {
		*now = now.Add(time.Second)
		_ = m.MetadataBackup()
	}
	if raw, err := os.ReadFile(path); err != nil || string(raw) != "edited backup" {
		t.Fatal("retention removed edited backup")
	}
}

func TestMetadataRetainsBoundedPreRestoreOriginals(t *testing.T) {
	m, now, export := metadataBackupFixture(t)
	for i := 0; i < originalKeep+4; i++ {
		*now = now.Add(time.Second)
		if err := m.MetadataPreview(export, ""); err != nil {
			t.Fatal(err)
		}
		if err := m.MetadataRestore(m.Snapshot().Metadata.Preview.Token); err != nil {
			t.Fatal(err)
		}
	}
	files, err := os.ReadDir(filepath.Join(filepath.Dir(m.path), "metadata-backups"))
	if err != nil {
		t.Fatal(err)
	}
	count := 0
	for _, f := range files {
		if strings.HasPrefix(f.Name(), "original-") {
			count++
		}
	}
	if count != originalKeep {
		t.Fatal("unbounded pre-restore originals", count)
	}
}

func TestMetadataImportsLegacyIndexWithoutChecksumDowngrade(t *testing.T) {
	m, _, export := metadataBackupFixture(t)
	raw, _ := os.ReadFile(export)
	state, _, err := decodeMetadata(raw)
	if err != nil {
		t.Fatal(err)
	}
	legacy := filepath.Join(t.TempDir(), "recordings.json")
	if err = replaceIndexFile(legacy, mustMetadataJSON(state)); err != nil {
		t.Fatal(err)
	}
	if err = m.MetadataPreview(legacy, ""); err != nil {
		t.Fatal(err)
	}
	preview := m.Snapshot().Metadata.Preview
	if !preview.LegacyIndex {
		t.Fatal("legacy index was presented as checksummed")
	}
	if err = m.MetadataRestore(preview.Token); err != nil {
		t.Fatal(err)
	}
	if m.state.Schedules[0].Enabled {
		t.Fatal("legacy restore left schedule enabled")
	}
	state.Version = 99
	if err = replaceIndexFile(legacy, mustMetadataJSON(state)); err != nil {
		t.Fatal(err)
	}
	if err = m.MetadataPreview(legacy, ""); err == nil {
		t.Fatal("unsupported legacy version accepted")
	}
	// Broken envelopes must not bypass their checksum through the legacy path.
	var envelope metadataEnvelope
	_ = json.Unmarshal(raw, &envelope)
	envelope.SHA256 = strings.Repeat("0", 64)
	if err = replaceIndexFile(legacy, mustMetadataJSON(envelope)); err != nil {
		t.Fatal(err)
	}
	if err = m.MetadataPreview(legacy, ""); err == nil {
		t.Fatal("bad envelope downgraded to unchecked legacy input")
	}
}

func TestMetadataRestoreKeepsKnownOccurrencesWhenSchedulesAreReenabled(t *testing.T) {
	m, now, export := metadataBackupFixture(t)
	*now = now.Add(70 * time.Minute)
	m.mu.Lock()
	state := m.state.clone()
	state.Seen["weekly:2026-01-05"] = true
	state.Seen["weekly:2026-01-06"] = true
	if err := m.commit(state); err != nil {
		t.Fatal(err)
	}
	m.mu.Unlock()
	if err := m.MetadataPreview(export, ""); err != nil {
		t.Fatal(err)
	}
	if err := m.MetadataRestore(m.Snapshot().Metadata.Preview.Token); err != nil {
		t.Fatal(err)
	}
	if !m.state.Seen["weekly:2026-01-05"] || !m.state.Seen["weekly:2026-01-06"] {
		t.Fatal("known occurrence ledger was rolled back")
	}
	schedule := m.state.Schedules[0]
	schedule.Enabled = true
	if err := m.UpsertSchedule(m.Snapshot().Revision, schedule); err != nil {
		t.Fatal(err)
	}
	tick(m)
	if len(m.jobs) != 0 {
		t.Fatal("re-enabling schedule repeated a captured occurrence")
	}
}

func TestMetadataRejectsUnsafeInvalidAndStaleInputs(t *testing.T) {
	for _, kind := range []string{"checksum", "schema", "symlink", "hardlink", "oversized", "shared-write"} {
		t.Run(kind, func(t *testing.T) {
			m, _, export := metadataBackupFixture(t)
			bad := filepath.Join(t.TempDir(), "bad.json")
			raw, _ := os.ReadFile(export)
			switch kind {
			case "checksum", "schema":
				var e metadataEnvelope
				_ = json.Unmarshal(raw, &e)
				if kind == "checksum" {
					e.SHA256 = strings.Repeat("0", 64)
				} else {
					e.SchemaVersion = 99
				}
				_ = os.WriteFile(bad, mustMetadataJSON(e), 0600)
			case "symlink":
				_ = os.Symlink(export, bad)
			case "hardlink":
				_ = os.Link(export, bad)
			case "oversized":
				_ = os.WriteFile(bad, bytes.Repeat([]byte("x"), metadataLimit+1), 0600)
			case "shared-write":
				// Prove that only changing the access rules invalidates this export.
				bad = export
				if err := m.MetadataPreview(bad, ""); err != nil {
					t.Fatal(err)
				}
				if err := grantSharedWrite(bad); err != nil {
					t.Fatal(err)
				}
			}
			before, _ := os.ReadFile(m.path)
			if err := m.MetadataPreview(bad, ""); err == nil {
				t.Fatal("unsafe input accepted")
			}
			after, _ := os.ReadFile(m.path)
			if !bytes.Equal(before, after) {
				t.Fatal("invalid preview changed index")
			}
		})
	}
	for _, kind := range []string{"revision", "disk", "source", "audio", "expired", "capture", "conflicting-file"} {
		t.Run(kind, func(t *testing.T) {
			m, now, export := metadataBackupFixture(t)
			if kind == "conflicting-file" {
				m.mu.Lock()
				m.state.Recordings[0].Folder = t.TempDir()
				m.state.Recordings[0].AudioSHA256 = ""
				m.mu.Unlock()
				if err := m.MetadataPreview(export, ""); err == nil {
					t.Fatal("conflicting identity accepted")
				}
				return
			}
			if err := m.MetadataPreview(export, ""); err != nil {
				t.Fatal(err)
			}
			token := m.Snapshot().Metadata.Preview.Token
			switch kind {
			case "revision":
				settings := m.state.Settings
				settings.StorageCapBytes++
				if err := m.SetSettings(m.state.Revision, settings); err != nil {
					t.Fatal(err)
				}
			case "source":
				if err := os.WriteFile(export, []byte("{}"), 0600); err != nil {
					t.Fatal(err)
				}
			case "disk":
				f, err := os.OpenFile(m.path, os.O_APPEND|os.O_WRONLY, 0600)
				if err != nil {
					t.Fatal(err)
				}
				_, _ = f.WriteString(" ")
				f.Close()
			case "audio":
				_ = os.Remove(filepath.Join(m.state.Settings.Folder, "saved.opus"))
			case "expired":
				*now = now.Add(6 * time.Minute)
			case "capture":
				m.mu.Lock()
				m.jobs["active"] = &activeJob{capture: &fakeCapture{done: make(chan CaptureResult, 1)}}
				m.mu.Unlock()
				t.Cleanup(func() { m.mu.Lock(); delete(m.jobs, "active"); m.mu.Unlock() })

			}
			before, _ := os.ReadFile(m.path)
			if err := m.MetadataRestore(token); err == nil {
				t.Fatal("stale or busy restore accepted")
			}
			after, _ := os.ReadFile(m.path)
			if !bytes.Equal(before, after) {
				t.Fatal("rejected restore changed index")
			}
		})
	}
}

func TestMetadataSnapshotRetainsNewLibraryWork(t *testing.T) {
	m, now := metadataFixture(t)
	*now = now.Add(time.Second)
	check := func(err error) {
		t.Helper()
		if err != nil {
			t.Fatal(err)
		}
	}
	check(m.AddBookmark("saved", Bookmark{Name: "First", Position: 5}))
	before := m.Snapshot()
	*now = now.Add(time.Second)
	backup := before.Metadata.Backups[0]
	if backup.Reason != "Automatic" {
		t.Fatal("missing automatic snapshot")
	}
	check(m.RemoveBookmark(before.Revision, "saved", before.Recordings[0].Bookmarks[0].ID))
	check(m.AddBookmark("saved", Bookmark{Name: "Second", Position: 20}))
	check(m.RenameRecording(m.Snapshot().Revision, "saved", "New title"))
	check(m.SetPlaybackPosition("saved", 27))
	folder := before.Settings.Folder
	path := filepath.Join(folder, "clip.opus")
	check(os.WriteFile(path, []byte("clip audio"), 0600))
	check(m.AddClip(Clip{Title: "Quote", Path: path, DurationSeconds: 3, SourceRecordingID: "saved", SourceStart: 10}))
	check(os.WriteFile(filepath.Join(folder, "later.opus"), []byte("new audio"), 0600))
	m.mu.Lock()
	state := m.state.clone()
	later := state.Recordings[0]
	later.ID, later.Filename, later.Bookmarks, later.AudioSHA256, later.Bytes = "later", "later.opus", nil, "", 9
	state.Recordings = append(state.Recordings, later)
	err := m.commit(state)
	m.mu.Unlock()
	check(err)
	check(m.MetadataPreview("", backup.ID))
	preview := m.Snapshot().Metadata.Preview
	if preview == nil || preview.Bookmarks != 2 || preview.Recordings != 2 || preview.Clips != 1 || preview.AvailableAudio != 3 || preview.RetainedNewer != 2 {
		t.Fatalf("incomplete preview %+v", preview)
	}
	check(m.MetadataRestore(preview.Token))
	got, err := loadState(m.path)
	check(err)
	if len(got.Recordings) != 2 || got.Recordings[1].ID != "later" || len(got.Clips) != 1 || got.Clips[0].Path != path {
		t.Fatal("lost newer library rows")
	}
	r := got.Recordings[0]
	if r.Label != "New title" || r.ResumePosition != 27 || len(r.Bookmarks) != 2 || r.Bookmarks[0].Name != "First" || r.Bookmarks[1].Name != "Second" {
		t.Fatalf("lost edits: %+v", r)
	}
	for name, want := range map[string]string{"saved.opus": "retained audio", "later.opus": "new audio", "clip.opus": "clip audio"} {
		raw, err := os.ReadFile(filepath.Join(folder, name))
		check(err)
		if string(raw) != want {
			t.Fatalf("restore changed %s", name)
		}
	}
}

func TestMetadataOversizedFolderStopsRotation(t *testing.T) {
	m, _, _ := metadataBackupFixture(t)
	dir := filepath.Join(m.config.DataDir, "metadata-backups")
	for i := 0; i < metadataDirectoryLimit; i++ {
		if err := os.WriteFile(filepath.Join(dir, newID()), []byte("private"), 0600); err != nil {
			t.Fatal(err)
		}
	}
	before, err := os.ReadDir(dir)
	if err != nil {
		t.Fatal(err)
	}
	if err = m.MetadataBackup(); err == nil {
		t.Fatal("added a backup to an oversized folder")
	}
	after, err := os.ReadDir(dir)
	if err != nil || len(after) != len(before) {
		t.Fatal("unexpected folder changes", err)
	}
}

func TestMetadataRestoreAfterRelinkingRecordingAndClip(t *testing.T) {
	m, _ := metadataFixture(t)
	check := func(err error) {
		t.Helper()
		if err != nil {
			t.Fatal(err)
		}
	}
	folder := m.Snapshot().Settings.Folder
	clip := filepath.Join(folder, "quote.opus")
	check(os.WriteFile(clip, []byte("clip audio"), 0600))
	check(m.AddClip(Clip{Title: "Quote", Path: clip, DurationSeconds: 4, SourceRecordingID: "saved", SourceStart: 16}))
	check(m.AddBookmark("saved", Bookmark{Name: "Quote", Position: 16}))
	original := m.Snapshot()
	clipID := original.Clips[0].ID
	export := filepath.Join(t.TempDir(), "original.json")
	check(m.MetadataExport(export))

	moved := t.TempDir()
	recordingPath := filepath.Join(moved, "saved.opus")
	clipPath := filepath.Join(moved, "moved quote.opus")
	check(os.Rename(filepath.Join(folder, "saved.opus"), recordingPath))
	check(os.Rename(clip, clipPath))
	check(m.LocateRecording(m.Snapshot().Revision, "saved", recordingPath))
	check(m.LocateClip(m.Snapshot().Revision, clipID, clipPath))
	check(m.MetadataPreview(export, ""))
	preview := m.Snapshot().Metadata.Preview
	if preview == nil || preview.AvailableAudio != 2 || preview.Bookmarks != 1 {
		t.Fatalf("preview lost relinked media or duplicated a bookmark: %+v", preview)
	}

	// A playback checkpoint leaves the editor revision unchanged but still
	// makes the preview stale. Applying it would rewind the listener.
	check(m.SetPlaybackPosition("saved", 27))
	if err := m.MetadataRestore(preview.Token); err == nil {
		t.Fatal("restore ignored playback since preview")
	}
	check(m.MetadataPreview(export, ""))
	check(m.MetadataRestore(m.Snapshot().Metadata.Preview.Token))
	check(m.Close())
	reopened, err := Open(m.config)
	check(err)
	defer reopened.Close()
	r, path, err := reopened.RecordingPath("saved")
	check(err)
	if path != recordingPath || r.ResumePosition != 27 || len(r.Bookmarks) != 1 || r.Bookmarks[0].ID != original.Recordings[0].Bookmarks[0].ID {
		t.Fatalf("restore changed the recording, progress or bookmark: %s %+v", path, r)
	}
	got, err := reopened.ClipPath(clipID)
	check(err)
	if got.Path != clipPath || got.SourceRecordingID != r.ID || got.SourceStart != 16 {
		t.Fatalf("restore changed the clip or its source: %+v", got)
	}
}

func TestAutomaticBackupFlushesPendingProgressOnce(t *testing.T) {
	m, now := metadataFixture(t)
	before := m.Snapshot().Metadata.Backups[0]
	*now = now.Add(time.Minute)
	if err := m.SetPlaybackPosition("saved", 27); err != nil {
		t.Fatal(err)
	}
	if m.Snapshot().Metadata.Backups[0] != before {
		t.Fatal("resume checkpoints should coalesce")
	}
	if err := m.Close(); err != nil {
		t.Fatal(err)
	}
	newest := m.Snapshot().Metadata.Backups[0]
	if newest == before || newest.Reason != "Automatic" {
		t.Fatal("shutdown did not preserve progress")
	}
	raw, err := readMetadataFile(filepath.Join(filepath.Dir(m.path), "metadata-backups", newest.ID), metadataLimit)
	if err != nil {
		t.Fatal(err)
	}
	state, _, err := decodeMetadata(raw)
	if err != nil || len(state.Recordings) != 1 || state.Recordings[0].ResumePosition != 27 {
		t.Fatal("last progress missing from verified snapshot", err)
	}
}

func TestAutomaticBackupClockRollbackAndCleanClose(t *testing.T) {
	m, now := metadataFixture(t)
	before := m.Snapshot().Metadata.Backups[0]
	*now = now.Add(-time.Hour)
	if err := m.SetPlaybackPosition("saved", 22); err != nil {
		t.Fatal(err)
	}
	after := m.Snapshot().Metadata.Backups[0]
	if before == after {
		t.Fatal("clock adjustment prevented backup")
	}
	*now = now.Add(time.Minute)
	if err := m.Close(); err != nil {
		t.Fatal(err)
	}
	if m.Snapshot().Metadata.Backups[0] != after {
		t.Fatal("clean shutdown displaced a useful snapshot")
	}
}
