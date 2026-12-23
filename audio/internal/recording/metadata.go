// Adapted from Yakker internal/recording (see ../../licenses/yakker.txt).
package recording

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io"
	"os"
	"path/filepath"
	"slices"
	"sort"
	"strconv"
	"strings"
	"time"
)

const metadataDirectoryLimit = 128
const metadataKeep = 8
const originalKeep = 3
const metadataLimit = maxIndexBytes + 4096

type MetadataBackup struct {
	ID        string `json:"id"`
	CreatedAt string `json:"createdAt"`
	Reason    string `json:"reason"`
	Bytes     int    `json:"bytes"`
}

type MetadataRestorePreview struct {
	LegacyIndex            bool   `json:"legacyIndex"`
	RecoveringCorruptIndex bool   `json:"recoveringCorruptIndex"`
	Token                  string `json:"token"`
	Schedules              int    `json:"schedules"`
	Recordings             int    `json:"recordings"`
	Clips                  int    `json:"clips,omitempty"`
	Bookmarks              int    `json:"bookmarks,omitempty"`
	AvailableAudio         int    `json:"availableAudio"`
	UnavailableAudio       int    `json:"unavailableAudio"`
	RetainedNewer          int    `json:"retainedNewer"`
}

type MetadataStatus struct {
	Writable bool                    `json:"writable"`
	Backups  []MetadataBackup        `json:"backups"`
	Keep     int                     `json:"keep"`
	Error    string                  `json:"error"`
	Message  string                  `json:"message"`
	Preview  *MetadataRestorePreview `json:"preview,omitempty"`
}

type metadataEnvelope struct {
	SchemaVersion int             `json:"schemaVersion"`
	CreatedAt     string          `json:"createdAt"`
	Reason        string          `json:"reason"`
	SHA256        string          `json:"sha256"`
	Index         json.RawMessage `json:"index"`
}

type metadataRestorePlan struct {
	path, backupID, sourceDigest string
	state                        diskState
	preview                      MetadataRestorePreview
	original                     string
	revision                     int64
	expires                      time.Time
	audioDigest                  string
}

func metadataDigest(raw []byte) string {
	sum := sha256.Sum256(raw)
	return hex.EncodeToString(sum[:])
}

func readMetadataAt(root *os.Root, name string, limit int64) ([]byte, error) {
	f, err := openMetadataAt(root, name, limit)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	raw, err := io.ReadAll(io.LimitReader(f, limit+1))
	if err != nil || int64(len(raw)) > limit {
		return nil, errors.New("metadata file could not be read within its size limit")
	}
	return raw, nil
}

// Most indexes put version first, so unchanged-schema writes read only a small
// decoder buffer. A future format change cannot replace the old index without
// first preserving its exact bytes, even if the old decoder cannot read it.
func preserveMetadataVersion(path string, version int) error {
	f, err := openMetadataFile(path, 2*maxIndexBytes)
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	if err != nil {
		return err
	}
	d := json.NewDecoder(io.LimitReader(f, 2*maxIndexBytes+1))
	first, e := d.Token()
	oldVersion := 0
	if e == nil && first == json.Delim('{') {
		for d.More() {
			key, e := d.Token()
			if e != nil {
				break
			}
			if key == "version" {
				_ = d.Decode(&oldVersion)
				break
			}
			var discard json.RawMessage
			if d.Decode(&discard) != nil {
				break
			}
		}
	}
	if oldVersion == version {
		f.Close()
		return nil
	}
	if _, err = f.Seek(0, io.SeekStart); err != nil {
		f.Close()
		return err
	}
	raw, err := io.ReadAll(io.LimitReader(f, 2*maxIndexBytes+1))
	f.Close()
	if err != nil || len(raw) > 2*maxIndexBytes {
		return errors.New("cannot preserve original metadata before a format change")
	}
	m := &Manager{path: path}
	root, err := m.metadataRoot()
	if err != nil {
		return err
	}
	defer root.Close()
	name := "original-" + metadataDigest(raw) + "-" + newID() + ".json"
	if err = writeManagedMetadata(root, name, raw); err != nil {
		return err
	}
	m.newestMetadataOriginal = name
	return m.refreshMetadataLocked()
}

func decodeMetadata(raw []byte) (diskState, metadataEnvelope, error) {
	var backup metadataEnvelope
	d := json.NewDecoder(bytes.NewReader(raw))
	d.DisallowUnknownFields()
	if int64(len(raw)) > metadataLimit || d.Decode(&backup) != nil || d.Decode(new(any)) != io.EOF || backup.SchemaVersion != 1 || parseTime(backup.CreatedAt).IsZero() || !textOK(backup.Reason, 80) || metadataDigest(backup.Index) != backup.SHA256 {
		return diskState{}, backup, errors.New("metadata backup format or checksum is invalid")
	}
	state, err := decodeState(backup.Index)
	return state, backup, err
}

func (m *Manager) metadataRoot() (*os.Root, error) {
	base, err := os.OpenRoot(filepath.Dir(m.path))
	if err != nil {
		return nil, errors.New("recording metadata folder is unavailable")
	}
	defer base.Close()
	if err = createBackupDir(base); err != nil && !errors.Is(err, os.ErrExist) {
		return nil, errors.New("cannot create metadata backup folder")
	}
	info, err := base.Lstat("metadata-backups")
	if err != nil || !info.IsDir() {
		return nil, errors.New("metadata backup folder must be a private directory")
	}
	root, err := base.OpenRoot("metadata-backups")
	if err != nil {
		return nil, errors.New("cannot open metadata backup folder")
	}
	opened, err := root.Stat(".")
	if err == nil && os.SameFile(info, opened) && privateMetadataDirectory(root, opened) {
		return root, nil
	}
	root.Close()
	return nil, errors.New("metadata backup folder must be private and owned by you")
}

func writeMetadataFile(root *os.Root, name string, raw []byte) error {
	f, err := createMetadataFile(root, name)
	if err != nil {
		return errors.New("choose a new metadata filename; existing files are never overwritten")
	}
	complete := false
	defer func() {
		f.Close()
		if !complete {
			_ = root.Remove(name)
		}
	}()
	if _, err = f.Write(raw); err == nil {
		err = f.Sync()
	}
	if closeErr := f.Close(); err == nil {
		err = closeErr
	}
	if err != nil {
		return errors.New("cannot save metadata backup")
	}
	dir, err := root.Open(".")
	if err == nil {
		err = syncDirectory(dir)
		dir.Close()
	}
	if err != nil {
		// Keep the completed copy when directory durability is uncertain.
		complete = true
		return errors.New("metadata backup saved but directory durability could not be confirmed")
	}
	complete = true
	return nil
}

func metadataName(name, prefix string) bool {
	if !strings.HasPrefix(name, prefix) || !strings.HasSuffix(name, ".json") {
		return false
	}
	hash := strings.TrimSuffix(strings.TrimPrefix(name, prefix), ".json")
	b, err := hex.DecodeString(hash)
	return err == nil && len(b) == 32 && hash == strings.ToLower(hash)
}

// Refuse to add files when an oversized directory would prevent rotation.
// Unknown files must never be removed to make room for a snapshot.
func writeManagedMetadata(root *os.Root, name string, raw []byte) error {
	if _, err := metadataEntries(root, metadataDirectoryLimit-1); err != nil {
		return err
	}
	return writeMetadataFile(root, name, raw)
}

func metadataEntries(root *os.Root, limit int) ([]os.DirEntry, error) {
	dir, err := root.Open(".")
	if err != nil {
		return nil, err
	}
	defer dir.Close()
	entries, err := dir.ReadDir(limit + 1)
	if err != nil && err != io.EOF || len(entries) > limit {
		return nil, errors.New("metadata backup folder has too many entries to inspect safely")
	}
	return entries, nil
}

// Unverifiable or edited files are preserved, never counted as disposable copies.
func (m *Manager) refreshMetadataLocked() error {
	root, err := m.metadataRoot()
	if err != nil {
		return err
	}
	defer root.Close()
	entries, err := metadataEntries(root, metadataDirectoryLimit)
	if err != nil {
		return err
	}
	backups := []MetadataBackup{}
	type original struct {
		name string
		time time.Time
	}
	originals := []original{}
	unverified := false
	for _, e := range entries {
		name := e.Name()
		parts := strings.Split(strings.TrimSuffix(name, ".json"), "-")
		isBackup := metadataName(name, "snapshot-")
		isOriginal := len(parts) == 3 && parts[0] == "original" && metadataName("original-"+parts[1]+".json", "original-") && identifier.MatchString(parts[2]) && strings.HasSuffix(name, ".json")
		if !isBackup && !isOriginal {
			unverified = true
			continue
		}
		raw, readErr := readMetadataAt(root, name, 2*maxIndexBytes)
		if readErr != nil || isBackup && name != "snapshot-"+metadataDigest(raw)+".json" || isOriginal && parts[1] != metadataDigest(raw) {
			unverified = true
			continue
		}
		if isOriginal {
			info, e := root.Stat(name)
			if e == nil {
				originals = append(originals, original{name, info.ModTime()})
			}
			continue
		}
		_, envelope, decodeErr := decodeMetadata(raw)
		if decodeErr != nil {
			unverified = true
			continue
		}
		backups = append(backups, MetadataBackup{name, envelope.CreatedAt, envelope.Reason, len(raw)})
	}
	sort.Slice(backups, func(i, j int) bool {
		if backups[i].ID == m.newestMetadataSnapshot || backups[j].ID == m.newestMetadataSnapshot {
			return backups[i].ID == m.newestMetadataSnapshot
		}
		if backups[i].CreatedAt == backups[j].CreatedAt {
			return backups[i].ID > backups[j].ID
		}
		return parseTime(backups[i].CreatedAt).After(parseTime(backups[j].CreatedAt))
	})
	for len(backups) > metadataKeep {
		if err = root.Remove(backups[len(backups)-1].ID); err != nil {
			return errors.New("cannot remove an old verified metadata backup")
		}
		backups = backups[:len(backups)-1]
	}
	sort.Slice(originals, func(i, j int) bool {
		if originals[i].name == m.newestMetadataOriginal || originals[j].name == m.newestMetadataOriginal {
			return originals[i].name == m.newestMetadataOriginal
		}
		return originals[i].time.After(originals[j].time)
	})
	for _, o := range originals[min(originalKeep, len(originals)):] {
		if err = root.Remove(o.name); err != nil {
			return errors.New("cannot remove an old preserved metadata original")
		}
	}
	m.metadata.Backups, m.metadata.Keep = backups, metadataKeep
	if unverified {
		return errors.New("unrecognized or changed metadata backup files were preserved")
	}
	return nil
}

func (m *Manager) saveMetadataLocked(reason string) error {
	if err := validateState(m.state); err != nil {
		return errors.New("only a valid recording index can be backed up")
	}
	index, err := json.Marshal(m.state)
	if err != nil || len(index) > maxIndexBytes {
		return errors.New("recording index exceeds the metadata backup limit")
	}
	raw, err := json.Marshal(metadataEnvelope{1, m.config.Now().UTC().Format(time.RFC3339Nano), reason, metadataDigest(index), index})
	if err != nil {
		return err
	}
	root, err := m.metadataRoot()
	if err != nil {
		return err
	}
	defer root.Close()
	name := "snapshot-" + metadataDigest(raw) + ".json"
	if existing, e := readMetadataAt(root, name, metadataLimit); e == nil && bytes.Equal(existing, raw) {
		m.metadataPending = false
		return m.refreshMetadataLocked()
	}
	if err = writeManagedMetadata(root, name, raw); err != nil {
		return err
	}
	m.newestMetadataSnapshot = name
	m.metadataPending = false
	m.lastMetadataBackup = m.config.Now()
	return m.refreshMetadataLocked()
}

func (m *Manager) automaticMetadataLocked(force bool) {
	elapsed := m.config.Now().Sub(m.lastMetadataBackup)
	if m.readOnly || m.closed || !force && elapsed >= 0 && elapsed < 30*time.Minute {
		return
	}
	if err := m.saveMetadataLocked("Automatic"); err != nil {
		m.metadata.Error = err.Error()
	} else {
		m.metadata.Error = ""
	}
}

func (m *Manager) MetadataBackup() error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.closed || m.readOnly {
		return errors.New("restore the recording index before making a new backup")
	}
	if err := m.saveMetadataLocked("Manual"); err != nil {
		return err
	}
	m.metadata.Error, m.metadata.Message = "", "Recording metadata backed up. Audio files are not included."
	m.notify()
	return nil
}

func (m *Manager) MetadataExport(path string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.closed || m.readOnly || !filepath.IsAbs(path) || !textOK(path, 4096) {
		return errors.New("export requires a valid recording index and a new local filename")
	}
	if err := validateState(m.state); err != nil {
		return err
	}
	index, err := json.Marshal(m.state)
	if err != nil || len(index) > maxIndexBytes {
		return errors.New("recording metadata exceeds its size limit")
	}
	raw, err := json.Marshal(metadataEnvelope{1, m.config.Now().UTC().Format(time.RFC3339Nano), "Export", metadataDigest(index), index})
	if err != nil {
		return err
	}
	root, err := os.OpenRoot(filepath.Dir(path))
	if err != nil {
		return errors.New("export folder is unavailable")
	}
	defer root.Close()
	if err = writeMetadataFile(root, filepath.Base(path), raw); err != nil {
		return err
	}
	m.metadata.Message = "Metadata exported. Keep this file private because it contains recording paths and station URLs. Audio is excluded."
	m.notify()
	return nil
}

func (m *Manager) metadataIdleLocked() error {
	if m.closed || len(m.jobs) != 0 {
		return errors.New("finish recordings before restoring metadata")
	}
	for _, r := range m.state.Recordings {
		if r.Resume {
			return errors.New("wait for pending recording recovery before restoring metadata")
		}
	}
	return nil
}

func (m *Manager) originalMetadataLocked() ([]byte, string, error) {
	raw, err := readMetadataFile(m.path, 2*maxIndexBytes)
	if err != nil {
		return nil, "", errors.New("cannot preserve the original recording index; restore was not started")
	}
	return raw, metadataDigest(raw), nil
}

func metadataAudio(state diskState) (int, int, string) {
	available, missing := 0, 0
	var identity strings.Builder
	for _, r := range state.Recordings {
		if r.Filename == "" {
			continue
		}
		info, path, err := managedInfo(r)
		if err != nil {
			missing++
			identity.WriteString(r.ID + ":missing\n")
		} else {
			available++
			identity.WriteString(r.ID + ":" + path + ":" + info.ModTime().UTC().Format(time.RFC3339Nano) + ":" + strconv.FormatInt(info.Size(), 10) + "\n")
		}
	}
	for _, clip := range state.Clips {
		if clip.audioAvailable() {
			available++
			identity.WriteString(clip.ID + ":" + clip.Path + ":" + clip.ModifiedAt + "\n")
		} else {
			missing++
			identity.WriteString(clip.ID + ":missing\n")
		}
	}
	return available, missing, metadataDigest([]byte(identity.String()))
}

func mustMetadataJSON(value any) []byte { raw, _ := json.Marshal(value); return raw }

func (m *Manager) readRestoreSource(path, backupID string) ([]byte, error) {
	if backupID == "" {
		return readMetadataFile(path, metadataLimit)
	}
	if path != "" || !metadataName(backupID, "snapshot-") {
		return nil, errors.New("choose a verified metadata backup")
	}
	root, err := m.metadataRoot()
	if err != nil {
		return nil, err
	}
	defer root.Close()
	raw, err := readMetadataAt(root, backupID, metadataLimit)
	if err != nil {
		return nil, err
	}
	if backupID != "snapshot-"+metadataDigest(raw)+".json" {
		return nil, errors.New("metadata backup has changed")
	}
	return raw, nil
}

func (m *Manager) MetadataPreview(path, backupID string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.restorePlan, m.metadata.Preview = nil, nil
	if err := m.metadataIdleLocked(); err != nil {
		return err
	}
	raw, err := m.readRestoreSource(path, backupID)
	if err != nil {
		return err
	}
	state, _, err := decodeMetadata(raw)
	legacy := false
	if err != nil && backupID == "" {
		state, err = decodeState(raw)
		legacy = err == nil
	}
	if err != nil {
		return err
	}
	_, original, err := m.originalMetadataLocked()
	if err != nil {
		return err
	}
	now := m.config.Now()
	preview := MetadataRestorePreview{Token: newID(), Schedules: len(state.Schedules), RecoveringCorruptIndex: m.corruptIndex, LegacyIndex: legacy}
	if !m.corruptIndex {
		if err := mergeMetadata(&state, m.state, &preview); err != nil {
			return err
		}
	}
	for i := range state.Schedules {
		state.Schedules[i].Enabled = false
		state.RuleFrom[state.Schedules[i].ID] = timestamp(now)
	}
	for i := range state.Recordings {
		r := &state.Recordings[i]
		// Retained history must also retain occurrence identity. Re-enabling a
		// reviewed schedule must not repeat an already captured current window.
		id, date, ok := strings.Cut(r.Occurrence, ":")
		if _, err := time.Parse("2006-01-02", date); ok && err == nil && identifier.MatchString(id) {
			state.Seen[r.Occurrence] = true
		}
		r.Resume, r.Deleting, r.ResumeAfter, r.Failures = false, false, "", 0
		if r.Status == "recording" {
			r.Status, r.Reason = "partial", "Capture was interrupted before this metadata backup; retained audio only"
		}
	}
	state.Cursor, state.Revision = timestamp(now), m.state.Revision+1
	if prior := parseTime(m.state.Cursor); !m.readOnly && prior.After(now) {
		state.Cursor = m.state.Cursor
	}
	pruneSeen(&state)
	if err = validateState(state); err != nil || len(mustMetadataJSON(state)) > maxIndexBytes {
		return errors.New("restored metadata exceeds the supported index limits")
	}
	preview.Recordings = len(state.Recordings)
	preview.Clips = len(state.Clips)
	for _, rec := range state.Recordings {
		preview.Bookmarks += len(rec.Bookmarks)
	}
	var audioDigest string
	preview.AvailableAudio, preview.UnavailableAudio, audioDigest = metadataAudio(state)
	m.restorePlan = &metadataRestorePlan{path: path, backupID: backupID, sourceDigest: metadataDigest(raw),
		state: state, preview: preview, original: original, revision: m.state.Revision, expires: now.Add(5 * time.Minute), audioDigest: audioDigest}
	m.metadata.Preview, m.metadata.Message = &preview, ""
	m.notify()
	return nil
}

func (m *Manager) MetadataRestore(token string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if err := m.metadataIdleLocked(); err != nil {
		return err
	}
	plan := m.restorePlan
	if plan == nil || token == "" || token != plan.preview.Token || plan.revision != m.state.Revision || !m.config.Now().Before(plan.expires) {
		return errors.New("restore preview expired or metadata changed; preview again")
	}
	source, err := m.readRestoreSource(plan.path, plan.backupID)
	if err != nil || metadataDigest(source) != plan.sourceDigest {
		return errors.New("metadata backup changed; preview again")
	}
	raw, original, err := m.originalMetadataLocked()
	if err != nil {
		return err
	}
	_, _, audio := metadataAudio(plan.state)
	if original != plan.original || audio != plan.audioDigest {
		return errors.New("metadata or recording files changed; preview again")
	}
	root, err := m.metadataRoot()
	if err != nil {
		return err
	}
	name := "original-" + original + "-" + newID() + ".json"
	err = writeManagedMetadata(root, name, raw)
	root.Close()
	if err != nil {
		return err
	}
	m.newestMetadataOriginal = name
	m.restorePlan, m.metadata.Preview = nil, nil
	if err = replaceIndexFile(m.path, mustMetadataJSON(plan.state)); err != nil {
		return m.persistenceFailed(plan.state, err)
	}
	m.state, m.readOnly, m.err, m.lastNow = plan.state, false, "", m.config.Now()
	m.resetNoticesLocked()
	m.corruptIndex = false
	m.order = snapshotOrder{}
	m.readinessAt = time.Time{}
	m.metadata.Message = "Metadata restored. Schedules are paused for review. Audio files are unchanged."
	m.automaticMetadataLocked(true)
	m.notify()
	return nil
}

// The current library wins on shared IDs. In particular, a snapshot taken
// mid-capture must not undo finalization, a later Locate, or playback progress.
// Reintroduce missing bookmarks and rows, rejecting conflicts or overflow
// instead of silently dropping either copy.
func mergeMetadata(state *diskState, current diskState, preview *MetadataRestorePreview) error {
	state.Version = max(state.Version, current.Version)
	for occurrence := range current.Seen {
		state.Seen[occurrence] = true
	}
	ids := make(map[string]int, len(state.Recordings))
	for i, row := range state.Recordings {
		ids[row.ID] = i
	}
	for _, row := range current.Recordings {
		i, found := ids[row.ID]
		if !found {
			state.Recordings = append(state.Recordings, row)
			preview.RetainedNewer++
			continue
		}
		old := state.Recordings[i]
		sameDigest := old.AudioSHA256 != "" && old.AudioSHA256 == row.AudioSHA256
		finalized := old.Filename == row.ID+".partial" && row.Filename == row.ID+".opus"
		if !sameDigest && (old.Folder != row.Folder || (old.Filename != row.Filename && !finalized) ||
			(old.AudioSHA256 != "" && row.AudioSHA256 != "")) {
			return errors.New("recording identifiers refer to different audio files; choose a matching backup")
		}
		row.Bookmarks = slices.Clone(row.Bookmarks)
		for _, mark := range old.Bookmarks {
			if !slices.ContainsFunc(row.Bookmarks, func(b Bookmark) bool { return b.ID == mark.ID }) {
				row.Bookmarks = append(row.Bookmarks, mark)
			}
		}
		slices.SortStableFunc(row.Bookmarks, compareBookmarkPosition)
		state.Recordings[i] = row
	}
	clipIDs := make(map[string]int, len(state.Clips))
	for i, clip := range state.Clips {
		clipIDs[clip.ID] = i
	}
	for _, clip := range current.Clips {
		if i, found := clipIDs[clip.ID]; found {
			old := state.Clips[i]
			if (clip.AudioSHA256 == "" || old.AudioSHA256 != clip.AudioSHA256) &&
				(old.Path != clip.Path || old.Bytes != clip.Bytes || old.ModifiedAt != clip.ModifiedAt || (clip.AudioSHA256 != "" && old.AudioSHA256 != "")) {
				return errors.New("clip identifiers refer to different audio files; choose a matching backup")
			}
			state.Clips[i] = clip
		} else {
			state.Clips = append(state.Clips, clip)
			preview.RetainedNewer++
		}
	}
	return validateClips(state.Clips, state.Version)
}

func metadataChanged(old, next diskState) bool {
	if old.Version != next.Version || old.Settings != next.Settings || !slices.Equal(old.Clips, next.Clips) || len(old.Recordings) != len(next.Recordings) || !bytes.Equal(mustMetadataJSON(old.Schedules), mustMetadataJSON(next.Schedules)) {
		return true
	}
	for i, a := range old.Recordings {
		b := next.Recordings[i]
		if a.ID != b.ID || a.Status != b.Status || a.Label != b.Label || a.Folder != b.Folder || a.Filename != b.Filename || !slices.Equal(a.Bookmarks, b.Bookmarks) {
			return true
		}
	}
	return false
}
