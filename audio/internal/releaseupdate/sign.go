package releaseupdate

import (
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"slices"
	"strings"
)

func openBounded(path string, limit int64) (*os.File, error) {
	info, err := os.Lstat(path)
	if err != nil {
		return nil, err
	}
	if !info.Mode().IsRegular() || info.Size() <= 0 || info.Size() > limit {
		return nil, errors.New("invalid release file type or size")
	}
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	opened, err := f.Stat()
	if err != nil || !os.SameFile(info, opened) || !opened.Mode().IsRegular() {
		f.Close()
		return nil, errors.New("release file changed during open")
	}
	return f, nil
}
func readBounded(path string, limit int64) ([]byte, error) {
	f, err := openBounded(path, limit)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	b, err := io.ReadAll(io.LimitReader(f, limit+1))
	if int64(len(b)) > limit {
		return nil, errors.New("release file too large")
	}
	return b, err
}

type inventory struct {
	Format  int                 `json:"format"`
	Archive string              `json:"archive"`
	Version string              `json:"version"`
	SHA256  string              `json:"sha256"`
	Files   map[string]fileInfo `json:"files"`
}

func readInventory(path, version, target, hash string) (fileInfo, error) {
	raw, err := readBounded(path+inventorySuffix, maxInventory)
	if err != nil {
		return fileInfo{}, err
	}
	var inv inventory
	if json.Unmarshal(raw, &inv) != nil || inv.Format != 1 || inv.Archive != archiveName(version, target) || inv.Version != version || inv.SHA256 != hash {
		return fileInfo{}, errors.New("package inventory does not match release")
	}
	prefix, suffix := "usr/bin/", ""
	switch target {
	case "windows-x86_64":
		prefix, suffix = "bin/", ".exe"
	case "macos-arm64", "macos-x86_64":
		prefix = "a-sports-app.app/Contents/MacOS/"
	}
	for _, program := range []string{"a-sports-app", "a-sports-audio"} {
		if !inv.Files[prefix+program+suffix].valid(maxArchive) {
			return fileInfo{}, errors.New("missing desktop or recorder inventory entry")
		}
	}
	sum := sha256.Sum256(raw)
	return fileInfo{int64(len(raw)), hex.EncodeToString(sum[:])}, nil
}

// Sign binds the exact reviewed archives and their adjacent inventories to
// one stable tag. Package review and platform signing precede this step.
func Sign(key ed25519.PrivateKey, paths []string) ([]byte, error) {
	if len(key) != ed25519.PrivateKeySize {
		return nil, errors.New("invalid signing key")
	}
	m := manifest{Schema: 1, Repository: repository}
	for _, path := range paths {
		version, a, err := inspect(path)
		if err != nil {
			return nil, fmt.Errorf("%s: %w", path, err)
		}
		if m.Tag != "" && m.Tag != "v"+version {
			return nil, errors.New("mixed package versions")
		}
		m.Tag = "v" + version
		m.Assets = append(m.Assets, a)
	}
	if err := m.validate(); err != nil {
		return nil, err
	}
	slices.SortFunc(m.Assets, func(a, b asset) int { return strings.Compare(a.Target, b.Target) })
	body, err := json.Marshal(m)
	if err != nil {
		return nil, err
	}
	return json.Marshal(envelope{m, ed25519.Sign(key, body)})
}

func inspect(path string) (string, asset, error) {
	name := filepath.Base(path)
	version, _, _ := strings.Cut(strings.TrimPrefix(name, "a-sports-app-"), "-")
	if _, err := parseVersion(version); err != nil {
		return "", asset{}, err
	}
	var a asset
	for target := range extensions {
		if name == archiveName(version, target) {
			a.Target = target
			break
		}
	}
	if a.Target == "" {
		return "", asset{}, errors.New("unsupported package filename")
	}
	f, err := openBounded(path, maxArchive)
	if err != nil {
		return "", asset{}, err
	}
	defer f.Close()
	h := sha256.New()
	n, err := io.Copy(h, io.LimitReader(f, maxArchive+1))
	if err != nil {
		return "", asset{}, err
	}
	a.Archive = fileInfo{n, hex.EncodeToString(h.Sum(nil))}
	a.Inventory, err = readInventory(path, version, a.Target, a.Archive.SHA256)
	return version, a, err
}
