package recording

import (
	"cmp"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"io"
	"math"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"time"
)

const (
	libraryIndexVersion = 2
	maxClips            = 1024
	maxBookmarks        = 64
	// The recorder exports at most two minutes of Opus. Bound verification reads
	// even if the selected file grows while it is being read.
	maxClipAudioBytes = 8 << 20
)

var errClipMismatch = errors.New("This file doesn’t match the saved clip audio. Choose the original Opus export.")

func validPosition(seconds float64) bool {
	return !math.IsNaN(seconds) && !math.IsInf(seconds, 0) && seconds >= 0
}

func validateBookmarks(bookmarks []Bookmark, duration float64, version int) error {
	if len(bookmarks) > maxBookmarks || (len(bookmarks) != 0 && version < libraryIndexVersion) {
		return errors.New("invalid recording bookmarks")
	}
	ids := make(map[string]bool, len(bookmarks))
	for _, mark := range bookmarks {
		if !identifier.MatchString(mark.ID) || ids[mark.ID] || !textOK(mark.Name, 256) || strings.TrimSpace(mark.Name) == "" || !validPosition(mark.Position) || mark.Position > duration {
			return errors.New("invalid recording bookmark")
		}
		ids[mark.ID] = true
	}
	return nil
}

func compareBookmarkPosition(a, b Bookmark) int { return cmp.Compare(a.Position, b.Position) }

func validClipPath(path string) bool {
	return textOK(path, 4096) && filepath.IsAbs(path) && filepath.Clean(path) == path && strings.EqualFold(filepath.Ext(path), ".opus")
}

func validateClip(clip Clip) error {
	if !identifier.MatchString(clip.ID) || !validClipPath(clip.Path) || !textOK(clip.Title, 256) || strings.TrimSpace(clip.Title) == "" || !textOK(clip.StationName, 256) || !textOK(clip.SourceTitle, 256) || parseTime(clip.CreatedAt).IsZero() || parseTime(clip.ModifiedAt).IsZero() || clip.Bytes <= 0 ||
		!validPosition(clip.DurationSeconds) || clip.DurationSeconds <= 0 || clip.DurationSeconds > 120.1 || !validPosition(clip.SourceStart) ||
		(clip.SourceRecordingID != "" && !identifier.MatchString(clip.SourceRecordingID)) {
		return errors.New("invalid clip metadata")
	}
	if clip.AudioSHA256 != "" {
		if sum, err := hex.DecodeString(clip.AudioSHA256); err != nil || len(sum) != sha256.Size || clip.AudioSHA256 != hex.EncodeToString(sum) || clip.Bytes > maxClipAudioBytes {
			return errors.New("invalid clip audio fingerprint")
		}
	}
	return nil
}

func validateClips(clips []Clip, version int) error {
	if len(clips) > maxClips || (len(clips) != 0 && version < libraryIndexVersion) {
		return errors.New("invalid clip collection")
	}
	ids, paths := make(map[string]bool, len(clips)), make(map[string]bool, len(clips))
	for _, clip := range clips {
		if validateClip(clip) != nil || ids[clip.ID] || paths[clip.Path] {
			return errors.New("invalid or duplicate clip metadata")
		}
		ids[clip.ID], paths[clip.Path] = true, true
	}
	return nil
}

// InfoMatches keeps an overwritten export from being presented as the old
// quote with its old source link. The player checks the opened file again.
func (clip Clip) InfoMatches(info os.FileInfo) bool {
	return info.Mode().IsRegular() && info.Size() == clip.Bytes && info.ModTime().Equal(parseTime(clip.ModifiedAt))
}

func (clip Clip) audioAvailable() bool {
	info, err := os.Lstat(clip.Path)
	return err == nil && clip.InfoMatches(info)
}

func readClipFingerprint(path string, expectedBytes int64) (os.FileInfo, string, error) {
	return audioFingerprint(path, expectedBytes, maxClipAudioBytes)
}

// A 12-hour program with padding is roughly 173 MB at the target bitrate.
// Bound verification even if a user selects an unrelated large file.
const maxRecordingBytes = 1 << 30

func audioFingerprint(path string, expectedBytes, limit int64) (os.FileInfo, string, error) {
	unavailable := errors.New("Choose a readable Opus file on this device.")
	file, err := OpenAudioFile(path)
	if err != nil {
		return nil, "", unavailable
	}
	defer file.Close()
	info, err := file.Stat()
	if err != nil || !info.Mode().IsRegular() || info.Size() <= 0 {
		return nil, "", unavailable
	}
	if expectedBytes > 0 && info.Size() != expectedBytes {
		return nil, "", errClipMismatch
	}
	if info.Size() > limit {
		return nil, "", errors.New("This audio file is too large to verify.")
	}
	hash := sha256.New()
	size, err := io.Copy(hash, io.LimitReader(file, info.Size()+1))
	// Confirm the path still points to the file we read.
	current, statErr := os.Lstat(path)
	if err != nil || size != info.Size() || statErr != nil || !os.SameFile(info, current) || info.Size() != current.Size() || !info.ModTime().Equal(current.ModTime()) {
		return nil, "", errors.New("The audio file changed while it was being read. Try again.")
	}
	return info, hex.EncodeToString(hash.Sum(nil)), nil
}

func (m *Manager) AddClip(clip Clip) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if err := m.writable(m.state.Revision); err != nil {
		return err
	}
	if !validClipPath(clip.Path) {
		return errors.New("Choose a local Opus file for the clip.")
	}
	info, digest, err := readClipFingerprint(clip.Path, 0)
	if err != nil {
		return err
	}
	clip.ID = newID()
	clip.CreatedAt = m.config.Now().UTC().Format(time.RFC3339Nano)
	clip.ModifiedAt = info.ModTime().UTC().Format(time.RFC3339Nano)
	clip.Bytes, clip.AudioSHA256 = info.Size(), digest
	clip.Playable, clip.CanLocate = false, false
	if err := validateClip(clip); err != nil {
		return err
	}
	s := m.state.clone()
	s.Version = libraryIndexVersion
	if i := slices.IndexFunc(s.Clips, func(c Clip) bool { return c.Path == clip.Path }); i >= 0 {
		clip.ID = s.Clips[i].ID
		s.Clips[i] = clip
	} else {
		if len(s.Clips) >= maxClips {
			return errors.New("Clip Library is full. Remove an older entry and try again.")
		}
		s.Clips = append(s.Clips, clip)
	}
	return m.commit(s)
}

func (m *Manager) LocateClip(revision int64, id, path string) error {
	if path == "" {
		return errors.New("Choose a local Opus file for the clip.")
	}
	return m.editClip(revision, id, nil, path)
}

// A title belongs to the Library, independent of the export filename.
// Apply an optional relink in the same commit so a mismatched file never
// leaves behind a partial edit. A missing export can still be renamed.
func (m *Manager) editClip(revision int64, id string, title *string, path string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if err := m.writable(revision); err != nil {
		return err
	}
	i := slices.IndexFunc(m.state.Clips, func(c Clip) bool { return c.ID == id })
	if i < 0 {
		return errors.New("Clip not found.")
	}
	clip := m.state.Clips[i]
	if title != nil {
		name := strings.TrimSpace(*title)
		if name == "" || !textOK(name, 256) {
			return errors.New("Enter a clip title of up to 256 bytes.")
		}
		clip.Title = name
	}
	if path != "" {
		if !validClipPath(path) {
			return errors.New("Choose a local Opus file for the clip.")
		}
		if clip.AudioSHA256 == "" {
			return errors.New("the recorder has no fingerprint to verify this clip. Return the original file to its previous location.")
		}
		if slices.ContainsFunc(m.state.Clips, func(c Clip) bool { return c.Path == path && c.ID != id }) {
			return errors.New("This file already belongs to another clip in Library.")
		}
		info, digest, err := readClipFingerprint(path, clip.Bytes)
		if err != nil {
			return err
		}
		if digest != clip.AudioSHA256 {
			return errClipMismatch
		}
		clip.Path = path
		clip.ModifiedAt = info.ModTime().UTC().Format(time.RFC3339Nano)
	}
	if clip == m.state.Clips[i] {
		return nil
	}
	s := m.state.clone()
	s.Clips[i] = clip
	return m.commit(s)
}

func (m *Manager) ClipPath(id string) (Clip, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, clip := range m.state.Clips {
		if clip.ID == id {
			if !clip.audioAvailable() {
				return Clip{}, errors.New("The clip file is missing or has changed.")
			}
			return clip, nil
		}
	}
	return Clip{}, errors.New("Clip not found.")
}

func (m *Manager) RemoveClip(revision int64, id string) error {
	return m.removeClip(revision, id, false)
}

func (m *Manager) DeleteClip(revision int64, id string) error {
	return m.removeClip(revision, id, true)
}

func (m *Manager) removeClip(revision int64, id string, deleteAudio bool) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if err := m.writable(revision); err != nil {
		return err
	}
	s := m.state.clone()
	i := slices.IndexFunc(s.Clips, func(c Clip) bool { return c.ID == id })
	if i < 0 {
		return errors.New("Clip not found.")
	}
	if deleteAudio {
		c := s.Clips[i]
		if err := removeVerified(c.Path, c.Bytes, c.AudioSHA256); err != nil {
			return err
		}
	}
	s.Clips = slices.Delete(s.Clips, i, i+1)
	return m.commit(s)
}

// A truncated final page can shorten the verified audio on stop or recovery.
// Preserve bookmark identity and ordering even if the tail was lost.
func (r *entry) finalizeDuration(seconds float64) {
	r.DurationSeconds = seconds
	for i := range r.Bookmarks {
		r.Bookmarks[i].Position = min(r.Bookmarks[i].Position, seconds)
	}
}

func (m *Manager) AddBookmark(recordingID string, mark Bookmark) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if err := m.writable(m.state.Revision); err != nil {
		return err
	}
	mark.Name = strings.TrimSpace(mark.Name)
	if mark.Name == "" || !textOK(mark.Name, 256) || !validPosition(mark.Position) {
		return errors.New("Enter a bookmark name and choose a position in the recording.")
	}
	s := m.state.clone()
	for i := range s.Recordings {
		rec := &s.Recordings[i]
		if rec.ID != recordingID {
			continue
		}
		if rec.Status == "recording" {
			info, _, err := managedInfo(*rec)
			if err != nil || info.Size() == 0 {
				return errors.New("Recording audio is missing or not ready.")
			}
			row := rec.Recording
			m.growingSnapshotLocked(&row, info)
			seconds := float64(row.GrowingFrames) / 48000
			if seconds <= 0 || mark.Position > seconds {
				return errors.New("This bookmark is outside the recorded audio.")
			}
			// Persist the verified duration with the mark so the index remains
			// valid across a crash. GrowingFrames stays runtime-only.
			rec.DurationSeconds = max(rec.DurationSeconds, seconds)
		}
		if rec.Deleting || rec.DurationSeconds <= 0 || mark.Position > rec.DurationSeconds+.25 {
			return errors.New("This bookmark is outside the saved recording.")
		}
		if len(rec.Bookmarks) >= maxBookmarks {
			return errors.New("This recording has reached its bookmark limit.")
		}
		mark.ID, mark.Position = newID(), min(mark.Position, rec.DurationSeconds)
		rec.Bookmarks = append(rec.Bookmarks, mark)
		slices.SortStableFunc(rec.Bookmarks, compareBookmarkPosition)
		s.Version = libraryIndexVersion
		return m.commit(s)
	}
	return errors.New("Original recording not found.")
}

func (m *Manager) RemoveBookmark(revision int64, recordingID, bookmarkID string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if err := m.writable(revision); err != nil {
		return err
	}
	s := m.state.clone()
	for i := range s.Recordings {
		rec := &s.Recordings[i]
		if rec.ID == recordingID {
			j := slices.IndexFunc(rec.Bookmarks, func(b Bookmark) bool { return b.ID == bookmarkID })
			if j < 0 {
				break
			}
			rec.Bookmarks = slices.Delete(rec.Bookmarks, j, j+1)
			return m.commit(s)
		}
	}
	return errors.New("Bookmark not found.")
}

func (r *entry) recordIdentity(path string, info os.FileInfo, result CaptureResult) {
	r.Bytes = info.Size()
	r.AudioSHA256 = result.AudioSHA256
	if r.AudioSHA256 == "" {
		// Recovery and backends without a streaming digest need one bounded pass.
		_, r.AudioSHA256, _ = audioFingerprint(path, r.Bytes, maxRecordingBytes)
	}
}

func (m *Manager) RenameClip(revision int64, id, title string) error {
	return m.editClip(revision, id, &title, "")
}

// Renaming changes only the displayed title. The managed filename continues
// to identify the original capture, even if two titles become identical.
func (m *Manager) RenameRecording(revision int64, id, title string) error {
	title = strings.TrimSpace(title)
	if title == "" || !textOK(title, 256) {
		return errors.New("enter a recording title of up to 256 bytes")
	}
	return m.editRecording(revision, id, func(r *entry) error { r.Label = title; return nil })
}

// LocateRecording accepts a moved managed file only after checking its
// original basename and content. The library never takes ownership of an
// arbitrary user-selected file.
func (m *Manager) LocateRecording(revision int64, id, path string) error {
	return m.editRecording(revision, id, func(r *entry) error {
		if !filepath.IsAbs(path) || filepath.Clean(path) != path || !textOK(path, 4096) || !managedName(id, filepath.Base(path)) {
			return errors.New("choose the original recording with its original filename")
		}
		if r.AudioSHA256 == "" || r.Bytes <= 0 {
			return errors.New("recording has no verified audio fingerprint")
		}
		_, digest, err := audioFingerprint(path, r.Bytes, maxRecordingBytes)
		if err != nil || digest != r.AudioSHA256 {
			return errors.New("file does not match the saved recording")
		}
		r.Folder, r.Filename = filepath.Dir(path), filepath.Base(path)
		if r.Status == "missing" {
			r.Status = "partial"
			r.Reason = "Reconnected retained audio"
		}
		return nil
	})
}

func (m *Manager) RemoveRecording(revision int64, id string) error {
	return m.editRecording(revision, id, nil)
}

func (m *Manager) editRecording(revision int64, id string, edit func(*entry) error) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if err := m.writable(revision); err != nil {
		return err
	}
	s := m.state.clone()
	for i := range s.Recordings {
		r := &s.Recordings[i]
		if r.ID != id {
			continue
		}
		if r.Deleting || r.Status == "recording" || m.jobs[id] != nil {
			return errors.New("finish recording before editing this entry")
		}
		if edit == nil {
			s.Recordings = slices.Delete(s.Recordings, i, i+1)
		} else if err := edit(r); err != nil {
			return err
		}
		return m.commit(s)
	}
	return errors.New("recording not found")
}
