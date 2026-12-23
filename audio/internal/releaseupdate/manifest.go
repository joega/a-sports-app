// Package releaseupdate verifies the desktop and recorder as a single release.
// The caller supplies the build's pinned key, never a key from the server.
package releaseupdate

import (
	"bytes"
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"regexp"
	"runtime"
	"strconv"
	"strings"
)

const (
	repository      = "joega/a-sports-app"
	maxManifest     = 32 << 10
	maxArchive      = 512 << 20
	maxInventory    = 8 << 20
	inventorySuffix = ".inventory.json"
)

var (
	ErrPublicKey   = errors.New("missing or invalid update verification key")
	versionPattern = regexp.MustCompile(`^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$`)
	extensions     = map[string]string{
		"linux-x86_64": ".AppImage", "windows-x86_64": ".zip",
		"macos-x86_64": ".zip", "macos-arm64": ".zip",
	}
)

// Target returns the package target or an empty string on unsupported hosts.
func Target() string {
	system, arch := runtime.GOOS, runtime.GOARCH
	if system == "darwin" {
		system = "macos"
	}
	if arch == "amd64" {
		arch = "x86_64"
	}
	target := system + "-" + arch
	if extensions[target] == "" {
		return ""
	}
	return target
}

func parseVersion(s string) ([3]uint64, error) {
	var v [3]uint64
	if !versionPattern.MatchString(s) {
		return v, errors.New("expected stable X.Y.Z version")
	}
	for i, part := range strings.Split(s, ".") {
		n, err := strconv.ParseUint(part, 10, 32)
		if err != nil {
			return v, errors.New("version component out of range")
		}
		v[i] = n
	}
	return v, nil
}

type fileInfo struct {
	Size   int64  `json:"bytes"`
	SHA256 string `json:"sha256"`
}

func (f fileInfo) valid(limit int64) bool {
	hash, err := hex.DecodeString(f.SHA256)
	return f.Size > 0 && f.Size <= limit && err == nil && len(hash) == sha256.Size && strings.ToLower(f.SHA256) == f.SHA256
}

type asset struct {
	Target    string   `json:"target"`
	Archive   fileInfo `json:"archive"`
	Inventory fileInfo `json:"inventory"`
}

func archiveName(version, target string) string {
	return "a-sports-app-" + version + "-" + target + extensions[target]
}

type manifest struct {
	Schema     int     `json:"schema"`
	Repository string  `json:"repository"`
	Tag        string  `json:"tag"`
	Assets     []asset `json:"assets"`
}

type envelope struct {
	Manifest  manifest `json:"manifest"`
	Signature []byte   `json:"signature"`
}

func (m manifest) validate() error {
	if m.Schema != 1 || m.Repository != repository || !strings.HasPrefix(m.Tag, "v") || len(m.Assets) == 0 {
		return errors.New("invalid update manifest")
	}
	if _, err := parseVersion(m.Tag[1:]); err != nil {
		return err
	}
	seen := map[string]bool{}
	for _, a := range m.Assets {
		if extensions[a.Target] == "" || seen[a.Target] || !a.Archive.valid(maxArchive) || !a.Inventory.valid(maxInventory) {
			return errors.New("invalid or duplicate release asset")
		}
		seen[a.Target] = true
	}
	return nil
}

func publicKey(pin string) ed25519.PublicKey {
	key, err := base64.StdEncoding.Strict().DecodeString(pin)
	if err != nil || len(key) != ed25519.PublicKeySize || base64.StdEncoding.EncodeToString(key) != pin || bytes.Equal(key, make([]byte, ed25519.PublicKeySize)) {
		return nil
	}
	return key
}
func ValidPublicKey(pin string) bool { return publicKey(pin) != nil }

func verify(raw []byte, key ed25519.PublicKey) (manifest, error) {
	var e envelope
	if len(raw) > maxManifest || json.Unmarshal(raw, &e) != nil {
		return manifest{}, errors.New("invalid signed update document")
	}
	// One exact wire format prevents duplicate, unknown and case-aliased
	// properties from being silently discarded by encoding/json.
	canonical, err := json.Marshal(e)
	if err != nil || !bytes.Equal(bytes.TrimSpace(raw), canonical) {
		return manifest{}, errors.New("noncanonical signed update document")
	}
	body, err := json.Marshal(e.Manifest)
	if err != nil || !ed25519.Verify(key, body, e.Signature) {
		return manifest{}, errors.New("update signature verification failed")
	}
	if err = e.Manifest.validate(); err != nil {
		return manifest{}, fmt.Errorf("signed update: %w", err)
	}
	return e.Manifest, nil
}
