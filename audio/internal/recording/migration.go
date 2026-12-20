// The split v1 layout follows Yakker's internal/recording/library_store.go
// (see ../../licenses/yakker.txt). Never Open a source Manager: startup can
// reconcile files, advance the scheduler and write a new index.
package recording

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"time"
)

type MigrationReport struct {
	Schedules      int      `json:"schedules"`
	Recordings     int      `json:"recordings"`
	Clips          int      `json:"clips"`
	Bookmarks      int      `json:"bookmarks"`
	Available      int      `json:"available"`
	Unavailable    int      `json:"unavailable"`
	Duplicates     int      `json:"duplicates"`
	Conflicts      int      `json:"conflicts"`
	Bytes          int64    `json:"bytes"`
	BackupBytes    int64    `json:"backupBytes"`
	Digest         string   `json:"digest"`
	ConflictIDs    []string `json:"conflictIds,omitempty"`
	UnavailableIDs []string `json:"unavailableIds,omitempty"`
}

type MigrationPlan struct {
	Report MigrationReport
	dirs   []string
	state  diskState
	media  []migrationMedia
	staged []byte
}

type migrationMedia struct {
	Source   string `json:"source"`
	Original string `json:"original"`
	Backup   string `json:"backup"`
	SHA256   string `json:"sha256"`
	Bytes    int64  `json:"bytes"`
	relative string
	seconds  float64
	selected bool
}

func emptyMigrationState(dir string) diskState {
	return diskState{
		Version: libraryIndexVersion, Revision: 1, Cursor: timestamp(time.Now()),
		Settings: Settings{Folder: filepath.Join(dir, "recordings"), StorageCapBytes: 5 << 30, FreeSpaceReserveBytes: 1 << 30, Concurrency: 3},
		Seen:     map[string]bool{}, RuleFrom: map[string]string{},
	}
}

func readMigrationIndex(dir, name string) ([]byte, error) {
	root, err := os.OpenRoot(dir)
	if err != nil {
		return nil, err
	}
	defer root.Close()
	f, err := openMigrationFile(root, name, maxIndexBytes)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	raw, err := io.ReadAll(io.LimitReader(f, maxIndexBytes+1))
	if err != nil || len(raw) > maxIndexBytes {
		return nil, errors.New("cannot read bounded DVR migration index")
	}
	return raw, nil
}

func readMigrationState(dir string) (diskState, error) {
	var empty diskState
	if !filepath.IsAbs(dir) || filepath.Clean(dir) != dir {
		return empty, errors.New("expected an absolute DVR directory")
	}
	if info, err := os.Lstat(dir); err != nil || !info.IsDir() {
		return empty, errors.New("unsafe or missing DVR directory")
	}
	if _, err := os.Lstat(filepath.Join(dir, "library-restore.json")); !errors.Is(err, os.ErrNotExist) {
		return empty, errors.New("finish Yakker library recovery before importing")
	}
	raw, err := readMigrationIndex(dir, "recordings.json")
	var s diskState
	missingCore := errors.Is(err, os.ErrNotExist)
	if missingCore {
		s = emptyMigrationState(dir)
		s.Version = 1
	} else if err != nil {
		return empty, err
	} else if s, err = decodeState(raw); err != nil {
		return empty, err
	}
	for _, r := range s.Recordings {
		if r.Status == "recording" || r.Deleting {
			return empty, errors.New("finish recording or deletion before importing")
		}
	}
	if s.Version == libraryIndexVersion {
		return s, nil
	}
	s.Version = libraryIndexVersion
	raw, err = readMigrationIndex(dir, "library.json")
	if !missingCore && errors.Is(err, os.ErrNotExist) {
		return s, nil
	}
	if err != nil {
		return empty, err
	}
	var extra struct {
		Version   int                   `json:"version"`
		Clips     []Clip                `json:"clips"`
		Bookmarks map[string][]Bookmark `json:"bookmarks"`
	}
	decoder := json.NewDecoder(bytes.NewReader(raw))
	decoder.DisallowUnknownFields()
	if decoder.Decode(&extra) != nil || decoder.Decode(new(any)) != io.EOF || extra.Version != 1 || len(extra.Bookmarks) > maxRecordings {
		return empty, errors.New("invalid Yakker clip and bookmark index")
	}
	if missingCore && len(extra.Bookmarks) > 0 {
		return empty, errors.New("Yakker bookmarks require the original recording index")
	}
	// Yakker can leave annotations for already removed recordings. Check
	// those entries too, but only attach bookmarks to the matching recording.
	for id, marks := range extra.Bookmarks {
		if !identifier.MatchString(id) || validateBookmarks(marks, math.MaxFloat64, libraryIndexVersion) != nil {
			return empty, errors.New("invalid Yakker bookmarks")
		}
	}
	s.Clips = extra.Clips
	for i, r := range s.Recordings {
		s.Recordings[i].Bookmarks = extra.Bookmarks[r.ID]
	}
	return s, validateState(s)
}

func migratedStation(id string) string {
	if suffix, ok := strings.CutPrefix(id, "user-"); ok && len(suffix) == 32 {
		if _, err := hex.DecodeString(suffix); err == nil {
			return "custom-" + id
		}
	}
	return id
}

// InspectMigration takes DVR directories in decreasing priority. Paths and
// fingerprints are private to the plan. Only the report is for display.
func InspectMigration(dirs []string) (*MigrationPlan, error) {
	p := &MigrationPlan{state: emptyMigrationState(""), dirs: append([]string(nil), dirs...)}
	h := sha256.New()
	enc := json.NewEncoder(h)
	seen := map[string]any{}
	keep := func(key string, value any) bool {
		old, exists := seen[key]
		if !exists {
			seen[key] = value
			return true
		}
		if reflect.DeepEqual(old, value) {
			p.Report.Duplicates++
		} else {
			p.Report.Conflicts++
			p.Report.ConflictIDs = append(p.Report.ConflictIDs, key)
		}
		return false
	}
	for n, dir := range dirs {
		s, err := readMigrationState(dir)
		if err != nil {
			return nil, fmt.Errorf("DVR source %d: %w", n+1, err)
		}
		if n == 0 {
			p.state.Settings = s.Settings
		}
		// A running but idle recorder checkpoints its cursor and revision.
		s.Revision, s.Cursor = 0, ""
		if err := enc.Encode(dir); err != nil {
			return nil, err
		}
		if err := enc.Encode(s); err != nil {
			return nil, err
		}
		for k := range s.Seen {
			p.state.Seen[k] = true
		}
		for _, r := range s.Schedules {
			r.StationID = migratedStation(r.StationID)
			r.Enabled = false
			r.NextStart, r.NextEnd, r.NextCaptureStart, r.NextCaptureEnd = "", "", "", ""
			if keep("schedule:"+r.ID, r) {
				p.state.Schedules = append(p.state.Schedules, r)
				p.state.RuleFrom[r.ID] = s.RuleFrom[r.ID]
			}
		}
		for _, r := range s.Recordings {
			r.StationID = migratedStation(r.StationID)
			r.Resume, r.ResumeAfter, r.Playable, r.ShowID = false, "", false, ""
			key := "recording:" + r.ID
			if r.Filename != "" {
				m := migrationMedia{
					Source: dir, Original: filepath.Join(r.Folder, r.Filename),
					relative: filepath.Join("recordings", r.Filename), Bytes: r.Bytes, seconds: r.DurationSeconds,
				}
				if !p.inspectFile(n, &m, r.AudioSHA256, nil) {
					r.Status = "missing"
				} else {
					r.AudioSHA256 = m.SHA256
					r.Bytes = m.Bytes
				}
			}
			r.Folder = ""
			if keep(key, r) {
				p.state.Recordings = append(p.state.Recordings, r)
				p.Report.Bookmarks += len(r.Bookmarks)
				if r.Filename != "" {
					p.selectFile(key)
				}
			}
		}
		for _, c := range s.Clips {
			key := "clip:" + c.ID
			m := migrationMedia{
				Source: dir, Original: c.Path, relative: filepath.Join("clips", c.ID+".opus"),
				Bytes: c.Bytes, seconds: c.DurationSeconds,
			}
			if p.inspectFile(n, &m, c.AudioSHA256, &c) {
				c.AudioSHA256 = m.SHA256
			}
			c.Path = m.relative
			c.Playable, c.CanLocate = false, false
			if keep(key, c) {
				p.state.Clips = append(p.state.Clips, c)
				p.selectFile(key)
			}
		}
	}
	if len(dirs) > 0 {
		if err := validateState(p.relocated(dirs[0])); err != nil {
			return nil, err
		}
	}
	if err := enc.Encode(p.media); err != nil {
		return nil, err
	}
	p.Report.Digest = hex.EncodeToString(h.Sum(nil))
	p.Report.Schedules, p.Report.Recordings, p.Report.Clips = len(p.state.Schedules), len(p.state.Recordings), len(p.state.Clips)
	return p, nil
}

func (p *MigrationPlan) inspectFile(n int, m *migrationMedia, want string, c *Clip) bool {
	limit := int64(maxRecordingBytes)
	if c != nil {
		limit = maxClipAudioBytes
	}
	info, sum, err := audioFingerprint(m.Original, m.Bytes, limit)
	ok := err == nil && (want == "" || want == sum) && (c == nil || c.InfoMatches(info))
	if ok {
		m.SHA256, m.Bytes = sum, info.Size()
		m.Backup = filepath.Join(fmt.Sprint(n), m.relative)
		p.Report.BackupBytes += m.Bytes
	}
	p.media = append(p.media, *m)
	return ok
}

func (p *MigrationPlan) selectFile(key string) {
	m := &p.media[len(p.media)-1]
	m.selected = true
	if m.SHA256 == "" {
		p.Report.Unavailable++
		p.Report.UnavailableIDs = append(p.Report.UnavailableIDs, key)
		return
	}
	p.Report.Available++
	p.Report.Bytes += m.Bytes
}

func (p *MigrationPlan) relocated(dir string) diskState {
	s := p.state.clone()
	s.Settings.Folder = filepath.Join(dir, "recordings")
	for i := range s.Recordings {
		s.Recordings[i].Folder = s.Settings.Folder
	}
	for i := range s.Clips {
		s.Clips[i].Path = filepath.Join(dir, s.Clips[i].Path)
	}
	return s
}

func (p *MigrationPlan) Verify() error {
	current, err := InspectMigration(p.dirs)
	if err != nil {
		return err
	}
	if current.Report.Digest != p.Report.Digest {
		return errors.New("DVR source changed since review")
	}
	return nil
}

func (p *MigrationPlan) CheckAudio(check func(path string, seconds float64) error) error {
	for _, m := range p.media {
		if m.SHA256 != "" {
			if err := check(m.Original, m.seconds); err != nil {
				return fmt.Errorf("DVR playback check failed for %s: %w", m.Backup, err)
			}
		}
	}
	return nil
}
