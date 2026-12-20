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
	"regexp"
)

func (p *MigrationPlan) checkDestination(dir string) error {
	for _, src := range p.dirs {
		if rel, err := filepath.Rel(src, dir); err == nil && filepath.IsLocal(rel) {
			return errors.New("DVR destination must be outside source directories")
		}
	}
	for _, m := range p.media {
		if rel, err := filepath.Rel(dir, m.Original); err == nil && filepath.IsLocal(rel) {
			return errors.New("DVR destination overlaps original audio")
		}
	}
	return nil
}

func (p *MigrationPlan) prepareMigrationDir(dir string) error {
	if !filepath.IsAbs(dir) || filepath.Clean(dir) != dir {
		return errors.New("expected an absolute staging directory")
	}
	if err := p.checkDestination(dir); err != nil {
		return err
	}
	if err := os.MkdirAll(dir, 0700); err != nil {
		return err
	}
	if err := ownedDirectory(dir, 0077); err != nil {
		return err
	}
	files, err := os.ReadDir(dir)
	if err != nil {
		return err
	}
	if len(files) > 0 {
		return errors.New("DVR staging directory must be empty")
	}
	return nil
}

func (m migrationMedia) verifyCopy(path string) error {
	_, sum, err := audioFingerprint(path, m.Bytes, maxRecordingBytes)
	if err != nil || sum != m.SHA256 {
		return errors.New("DVR audio copy did not match its reviewed fingerprint")
	}
	return nil
}

func (m migrationMedia) copyTo(path string) error {
	in, err := openClipFile(m.Original)
	if err != nil {
		return errors.New("cannot reopen reviewed DVR audio")
	}
	defer in.Close()
	info, err := in.Stat()
	if err != nil || !info.Mode().IsRegular() || info.Size() != m.Bytes {
		return errors.New("reviewed audio changed")
	}
	if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
		return err
	}
	out, err := os.OpenFile(path, os.O_CREATE|os.O_WRONLY|os.O_EXCL, 0600)
	if err != nil {
		return err
	}
	n, err := io.Copy(out, io.LimitReader(in, m.Bytes+1))
	if err == nil {
		err = out.Sync()
	}
	closeErr := out.Close()
	if err != nil || closeErr != nil || n != m.Bytes {
		return errors.New("failed to copy DVR audio")
	}
	if err := os.Chtimes(path, info.ModTime(), info.ModTime()); err != nil {
		return err
	}
	return m.verifyCopy(path)
}

// Backup includes losing conflicts. A manifest records the source path and
// fingerprint of every copy so the original metadata can be used for recovery.
func (p *MigrationPlan) Backup(dir string) error {
	if err := p.Verify(); err != nil {
		return err
	}
	if err := p.prepareMigrationDir(dir); err != nil {
		return err
	}
	for _, m := range p.media {
		if m.SHA256 == "" {
			continue
		}
		if err := m.copyTo(filepath.Join(dir, m.Backup)); err != nil {
			return err
		}
	}
	manifest, err := json.Marshal(p.media)
	if err != nil {
		return err
	}
	if len(manifest) > maxMigrationManifest {
		return errors.New("DVR backup manifest exceeds size limit")
	}
	return replaceIndexFile(filepath.Join(dir, "manifest.json"), manifest)
}

const maxMigrationManifest = 64 << 20

var backupAudioPath = regexp.MustCompile(`^(0|[1-9][0-9]*)/(recordings/[A-Za-z0-9][A-Za-z0-9_-]{0,95}\.(opus|partial)|clips/[A-Za-z0-9][A-Za-z0-9_-]{0,95}\.opus)$`)

// VerifyMigrationBackup needs only the private audio backup directory. The
// original source and media paths are descriptive, never inputs to file I/O.
func VerifyMigrationBackup(dir string) error {
	if !filepath.IsAbs(dir) || filepath.Clean(dir) != dir || ownedDirectory(dir, 0077) != nil {
		return errors.New("invalid private DVR backup directory")
	}
	root, err := os.OpenRoot(dir)
	if err != nil {
		return err
	}
	defer root.Close()
	f, err := openMigrationFile(root, "manifest.json", maxMigrationManifest)
	if err != nil {
		return err
	}
	defer f.Close()
	var media []migrationMedia
	d := json.NewDecoder(io.LimitReader(f, maxMigrationManifest+1))
	d.DisallowUnknownFields()
	if d.Decode(&media) != nil || d.Decode(new(any)) != io.EOF {
		return errors.New("invalid DVR backup manifest")
	}
	seen := make(map[string]bool, len(media))
	for _, m := range media {
		if m.Source == "" || m.Original == "" || m.Bytes < 0 {
			return errors.New("invalid DVR backup entry")
		}
		if m.Backup == "" && m.SHA256 == "" {
			continue
		} // unavailable at review
		if !backupAudioPath.MatchString(filepath.ToSlash(m.Backup)) || seen[m.Backup] || m.Bytes <= 0 || m.Bytes > maxRecordingBytes || len(m.SHA256) != sha256.Size*2 {
			return errors.New("invalid DVR backup audio reference")
		}
		seen[m.Backup] = true
		if err := m.verifyBackupFile(root); err != nil {
			return err
		}
	}
	return nil
}

// Some os.Root implementations resolve in-tree links even when given
// O_NOFOLLOW. Match the open handle to the actual directory entry.
func openMigrationFile(root *os.Root, name string, limit int64) (*os.File, error) {
	before, err := root.Lstat(name)
	if errors.Is(err, os.ErrNotExist) {
		return nil, os.ErrNotExist
	}
	if err != nil || !before.Mode().IsRegular() {
		return nil, errors.New("missing or unsafe DVR migration file")
	}
	f, err := openMetadataAt(root, name, limit)
	if err != nil {
		return nil, err
	}
	opened, err := f.Stat()
	if err != nil || !os.SameFile(before, opened) {
		f.Close()
		return nil, errors.New("DVR migration file changed while opening")
	}
	return f, nil
}

func (m migrationMedia) verifyBackupFile(root *os.Root) error {
	// os.Root prevents escape during the open. Also reject aliases inside the
	// root: every indexed path must identify its own independent private copy.
	for dir := filepath.Dir(m.Backup); dir != "."; dir = filepath.Dir(dir) {
		info, err := root.Lstat(dir)
		if err != nil || !info.IsDir() {
			return errors.New("invalid DVR backup subdirectory")
		}
	}
	f, err := openMigrationFile(root, m.Backup, m.Bytes)
	if err != nil {
		return err
	}
	defer f.Close()
	h := sha256.New()
	n, err := io.Copy(h, io.LimitReader(f, m.Bytes+1))
	if err != nil || n != m.Bytes || hex.EncodeToString(h.Sum(nil)) != m.SHA256 {
		return errors.New("DVR backup audio differs from its manifest")
	}
	return nil
}

// Stage writes final paths into a private unpublished directory. The caller
// owns cleanup on failure and atomic publication after all components verify.
func (p *MigrationPlan) Stage(dir, final string) error {
	if !filepath.IsAbs(final) || filepath.Clean(final) != final {
		return errors.New("expected an absolute final DVR directory")
	}
	if err := p.checkDestination(final); err != nil {
		return err
	}
	if err := p.Verify(); err != nil {
		return err
	}
	if err := p.prepareMigrationDir(dir); err != nil {
		return err
	}
	for _, name := range []string{"recordings", "clips"} {
		if err := os.Mkdir(filepath.Join(dir, name), 0700); err != nil {
			return err
		}
	}
	s := p.relocated(final)
	for _, m := range p.media {
		if !m.selected || m.SHA256 == "" {
			continue
		}
		if err := m.copyTo(filepath.Join(dir, m.relative)); err != nil {
			return err
		}
	}
	for i, c := range p.state.Clips {
		info, err := os.Lstat(filepath.Join(dir, c.Path))
		if errors.Is(err, os.ErrNotExist) {
			continue
		}
		if err != nil {
			return err
		}
		s.Clips[i].ModifiedAt = timestamp(info.ModTime())
	}
	if err := validateState(s); err != nil {
		return err
	}
	if err := persistState(filepath.Join(dir, "recordings.json"), s); err != nil {
		return err
	}
	raw, err := json.Marshal(s)
	if err != nil {
		return err
	}
	p.staged = raw
	return p.VerifyStaged(dir)
}

// VerifyStaged checks staged paths even before publication. No file is opened
// via an absolute path taken from the new index.
func (p *MigrationPlan) VerifyStaged(dir string) error {
	raw, err := readMigrationIndex(dir, "recordings.json")
	if err != nil {
		return err
	}
	if !bytes.Equal(raw, p.staged) {
		return errors.New("staged DVR index differs from reviewed import")
	}
	s, err := decodeState(raw)
	if err != nil {
		return err
	}
	for _, m := range p.media {
		if !m.selected {
			continue
		}
		path := filepath.Join(dir, m.relative)
		if m.SHA256 == "" {
			if _, err := os.Lstat(path); !errors.Is(err, os.ErrNotExist) {
				return errors.New("unexpected file for unavailable DVR audio")
			}
			continue
		}
		if err := m.verifyCopy(path); err != nil {
			return err
		}
	}
	for i, c := range p.state.Clips {
		info, err := os.Lstat(filepath.Join(dir, c.Path))
		if errors.Is(err, os.ErrNotExist) {
			continue
		}
		if err != nil || !s.Clips[i].InfoMatches(info) {
			return errors.New("staged clip timestamp or size changed")
		}
	}
	return nil
}
