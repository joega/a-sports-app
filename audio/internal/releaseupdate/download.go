package releaseupdate

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"time"
)

const releases = "https://github.com/" + repository + "/releases/"

// Release retains verified download details only for a newer matching target.
type Release struct {
	Version                           string
	Available                         bool
	Archive, ArchiveSHA, InventorySHA string
	raw                               []byte
	tag                               string
	selected                          asset
}

func redirect(req *http.Request, via []*http.Request) error {
	u := req.URL
	if len(via) < 5 && u.Scheme == "https" && u.User == nil {
		switch u.Host {
		case "github.com":
			if strings.HasPrefix(u.Path, "/"+repository+"/releases/download/") && !strings.Contains(u.Path, "..") {
				return nil
			}
		case "release-assets.githubusercontent.com", "objects.githubusercontent.com":
			return nil
		}
	}
	return errors.New("unsafe release redirect")
}

type source struct{ transport http.RoundTripper }

func (s source) get(ctx context.Context, url string, w io.Writer, limit int64) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return err
	}
	req.Header.Set("User-Agent", "a-sports-app-updater")
	req.Header.Set("Cache-Control", "no-cache")
	req.Header.Set("Accept-Encoding", "identity")
	client := http.Client{Transport: s.transport, CheckRedirect: redirect}
	resp, err := client.Do(req)
	if err != nil {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		// Redirect URLs can contain ephemeral credentials.
		return errors.New("release request failed")
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("release request: HTTP %d", resp.StatusCode)
	}
	if resp.ContentLength > limit {
		return errors.New("release response too large")
	}
	n, err := io.Copy(w, io.LimitReader(resp.Body, limit+1))
	if err != nil {
		return err
	}
	if n > limit {
		return errors.New("release response too large")
	}
	return nil
}

// Check obtains the signed stable manifest. Missing targets yield an empty release.
func Check(ctx context.Context, publicKey, currentVersion, target string) (Release, error) {
	return source{}.check(ctx, publicKey, currentVersion, target)
}
func (s source) check(ctx context.Context, pin, currentVersion, target string) (Release, error) {
	if !ValidPublicKey(pin) {
		return Release{}, ErrPublicKey
	}
	_, err := parseVersion(strings.TrimPrefix(currentVersion, "v"))
	if err != nil {
		return Release{}, err
	}
	if extensions[target] == "" {
		return Release{}, errors.New("unsupported release target")
	}
	ctx, cancel := context.WithTimeout(ctx, 20*time.Second)
	defer cancel()
	var raw bytes.Buffer
	if err = s.get(ctx, releases+"latest/download/update.json", &raw, maxManifest); err != nil {
		return Release{}, err
	}
	return resolve(raw.Bytes(), pin, currentVersion, target)
}

// ReadStaged rechecks selection against the installed version and pinned key.
// The caller must independently check the on-disk files against both digests.
func ReadStaged(path, publicKey, currentVersion, target string) (Release, error) {
	raw, err := readBounded(path, maxManifest)
	if err != nil {
		return Release{}, err
	}
	return resolve(raw, publicKey, currentVersion, target)
}

func resolve(raw []byte, pin, currentVersion, target string) (Release, error) {
	key := publicKey(pin)
	if key == nil {
		return Release{}, ErrPublicKey
	}
	if extensions[target] == "" {
		return Release{}, errors.New("unsupported release target")
	}
	current, err := parseVersion(strings.TrimPrefix(currentVersion, "v"))
	if err != nil {
		return Release{}, err
	}
	m, err := verify(raw, key)
	if err != nil {
		return Release{}, err
	}
	for _, a := range m.Assets {
		if a.Target == target {
			version := m.Tag[1:]
			latest, _ := parseVersion(version) // validated by verify
			if slices.Compare(latest[:], current[:]) <= 0 {
				return Release{Version: version}, nil
			}
			return Release{
				Version: version, Available: true, tag: m.Tag, selected: a, raw: raw,
				Archive: archiveName(version, target), ArchiveSHA: a.Archive.SHA256,
				InventorySHA: a.Inventory.SHA256,
			}, nil
		}
	}
	return Release{}, nil
}

// VerifyStaged checks both local files against a freshly authenticated Release.
func VerifyStaged(archive string, r Release) error {
	if !r.Available || r.tag != "v"+r.Version || filepath.Base(archive) != archiveName(r.Version, r.selected.Target) {
		return errors.New("staged filename does not match selected update")
	}
	version, a, err := inspect(archive)
	if err != nil {
		return err
	}
	if version != r.Version || a != r.selected {
		return errors.New("staged files do not match selected update")
	}
	return nil
}

// Download stages a verified pair. The caller owns the returned file's private
// directory on success. No installed files are changed.
func Download(ctx context.Context, r Release, parent string) (string, error) {
	return source{}.download(ctx, r, parent)
}
func (s source) download(ctx context.Context, r Release, parent string) (string, error) {
	if !r.Available || r.tag != "v"+r.Version || extensions[r.selected.Target] == "" || parent == "" {
		return "", errors.New("no verified update selected")
	}
	ctx, cancel := context.WithTimeout(ctx, 5*time.Minute)
	defer cancel()
	root, err := filepath.Abs(parent)
	if err != nil {
		return "", err
	}
	stage, err := os.MkdirTemp(root, ".update-download-")
	if err != nil {
		return "", err
	}
	success := false
	defer func() {
		if !success {
			_ = os.RemoveAll(stage)
		}
	}()
	name := archiveName(r.Version, r.selected.Target)
	path := filepath.Join(stage, name)
	url := releases + "download/" + r.tag + "/" + name
	if err = s.fetch(ctx, url+inventorySuffix, path+inventorySuffix, r.selected.Inventory); err != nil {
		return "", err
	}
	if _, err = readInventory(path, r.Version, r.selected.Target, r.selected.Archive.SHA256); err != nil {
		return "", err
	}
	if err = s.fetch(ctx, url, path, r.selected.Archive); err != nil {
		return "", err
	}
	if err = os.WriteFile(filepath.Join(stage, "update.json"), r.raw, 0600); err != nil {
		return "", err
	}
	if r.selected.Target == "linux-x86_64" {
		if err = os.Chmod(path, 0700); err != nil {
			return "", err
		}
	}
	success = true
	return path, nil
}

func (s source) fetch(ctx context.Context, url, path string, expected fileInfo) error {
	f, err := os.OpenFile(path, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0600)
	if err != nil {
		return err
	}
	h := sha256.New()
	w := io.MultiWriter(f, h)
	err = s.get(ctx, url, w, expected.Size)
	if err == nil {
		size, e := f.Seek(0, io.SeekCurrent)
		if e != nil || size != expected.Size || hex.EncodeToString(h.Sum(nil)) != expected.SHA256 {
			err = errors.New("release asset size or checksum mismatch")
		}
	}
	if err == nil {
		err = f.Sync()
	}
	return errors.Join(err, f.Close())
}
