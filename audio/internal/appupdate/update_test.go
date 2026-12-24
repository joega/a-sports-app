package appupdate

import (
	"archive/zip"
	"bytes"
	"context"
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/joega/a-sports-app/audio/internal/releaseupdate"
)

func isolateHome(t *testing.T) string {
	t.Helper()
	home := t.TempDir()
	for _, name := range []string{"HOME", "USERPROFILE", "LocalAppData", "XDG_CACHE_HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME"} {
		t.Setenv(name, home)
	}
	return home
}

func writeFixture(t *testing.T, path string, data []byte) {
	t.Helper()
	if err := os.WriteFile(path, data, 0600); err != nil {
		t.Fatal(err)
	}
}

// The packaging job supplies its actual host archive and adjacent inventory.
func TestPackagedUpdate(t *testing.T) {
	archive := os.Getenv("SPORTS_TEST_UPDATE_ARCHIVE")
	if archive == "" {
		t.Skip("no host package supplied")
	}
	exercisePackage(t, archive, releaseupdate.Target())
}

// Keep ZIP coverage on hosts that don't build the Windows or macOS packages.
func TestPortableZIPUpdate(t *testing.T) {
	for _, target := range []string{"windows-x86_64", "macos-arm64", "macos-x86_64"} {
		t.Run(target, func(t *testing.T) {
			name := "a-sports-app-1.10.0-" + target + ".zip"
			archive := filepath.Join(t.TempDir(), name)
			var data bytes.Buffer
			z := zip.NewWriter(&data)
			files := map[string]any{}
			for _, program := range []string{"a-sports-app", "a-sports-audio"} {
				path := "a-sports-app.app/Contents/MacOS/" + program
				if target == "windows-x86_64" {
					path = "bin/" + program + ".exe"
				}
				entry, err := z.Create(path)
				if err != nil {
					t.Fatal(err)
				}
				if _, err = io.WriteString(entry, program); err != nil {
					t.Fatal(err)
				}
				files[path] = map[string]any{"bytes": len(program), "sha256": fmt.Sprintf("%x", sha256.Sum256([]byte(program)))}
			}
			if err := z.Close(); err != nil {
				t.Fatal(err)
			}
			inv, err := json.Marshal(map[string]any{
				"format": 1, "archive": name, "version": "1.10.0",
				"sha256": fmt.Sprintf("%x", sha256.Sum256(data.Bytes())), "files": files,
			})
			if err != nil {
				t.Fatal(err)
			}
			writeFixture(t, archive, data.Bytes())
			writeFixture(t, archive+".inventory.json", inv)
			exercisePackage(t, archive, target)
		})
	}
}

type packageTransport func(*http.Request) (*http.Response, error)

func (f packageTransport) RoundTrip(req *http.Request) (*http.Response, error) {
	return f(req)
}

func exercisePackage(t *testing.T, archive, target string) {
	t.Helper()
	isolateHome(t)
	pub, key, err := ed25519.GenerateKey(nil)
	if err != nil {
		t.Fatal(err)
	}
	manifest, err := releaseupdate.Sign(key, []string{archive})
	if err != nil {
		t.Fatal(err)
	}
	name := filepath.Base(archive)
	version, _, _ := strings.Cut(strings.TrimPrefix(name, "a-sports-app-"), "-")
	const base = "https://github.com/joega/a-sports-app/releases/"
	const latest = base + "latest/download/update.json"
	asset := base + "download/v" + version + "/" + name
	requests := []string{latest, latest, asset + ".inventory.json", asset}
	// Nonparallel test. Intercept only the HTTP boundary, including any
	// accidental network request after restart. Never fall back to the host.
	original := http.DefaultTransport
	t.Cleanup(func() { http.DefaultTransport = original })
	http.DefaultTransport = packageTransport(func(req *http.Request) (*http.Response, error) {
		url := req.URL.String()
		if len(requests) == 0 || req.Method != http.MethodGet || url != requests[0] {
			t.Errorf("unexpected update request: %s %s", req.Method, url)
			return nil, errors.New("unexpected request")
		}
		requests = requests[1:]
		var body io.ReadCloser
		if url == latest {
			body = io.NopCloser(bytes.NewReader(manifest))
		} else {
			f, err := os.Open(archive + strings.TrimPrefix(url, asset))
			if err != nil {
				return nil, err
			}
			body = f
		}
		return &http.Response{StatusCode: http.StatusOK, Body: body, ContentLength: -1}, nil
	})

	cache, err := os.UserCacheDir()
	if err != nil || !filepath.IsAbs(cache) {
		t.Fatal("missing isolated cache", err)
	}
	root := filepath.Join(cache, "a-sports-app", "updates")
	pin := base64.StdEncoding.EncodeToString(pub)
	// Construct a fresh worker for every command. Only synthetic non-host
	// targets need to override the normal platform detection.
	run := func(op, expected string) Result {
		if target == releaseupdate.Target() {
			return Run(t.Context(), pin, "0.0.0", op, expected, "")
		}
		w := worker{key: pin, version: "0.0.0", target: target, root: root, kind: "portable",
			check: releaseupdate.Check, download: releaseupdate.Download}
		return w.run(t.Context(), op, expected, "")
	}
	if got := run("check", ""); got != (Result{State: "available", Kind: "portable", Version: version}) || len(requests) != 3 {
		t.Fatalf("missing offer for %s: %+v", target, got)
	}
	staged := Result{State: "staged", Kind: "portable", Version: version, Folder: filepath.Join(root, "ready")}
	if got := run("download", version); got != staged || len(requests) != 0 {
		t.Fatalf("staging failed: %+v, pending requests %v", got, requests)
	}
	if got := run("status", ""); got != staged {
		t.Fatalf("restart did not recover the package: %+v", got)
	}
	if got := run("verify", version); got != staged {
		t.Fatalf("manual handoff lost the verified package: %+v", got)
	}
	if got := run("apply", version); got != (Result{State: "deferred", Kind: "portable"}) {
		t.Fatalf("portable package should require manual installation: %+v", got)
	}
	// Keep the staged file length intact. Checking size alone cannot detect this.
	f, err := os.OpenFile(filepath.Join(staged.Folder, name), os.O_RDWR, 0)
	if err != nil {
		t.Fatal(err)
	}
	var b [1]byte
	if _, err = f.ReadAt(b[:], 0); err == nil {
		b[0] ^= 1
		_, err = f.WriteAt(b[:], 0)
	}
	if err = errors.Join(err, f.Close()); err != nil {
		t.Fatal(err)
	}
	for _, op := range []string{"status", "verify", "apply"} {
		if got := run(op, version); got != (Result{State: "error", Kind: "portable"}) {
			t.Fatalf("%s accepted a damaged package: %+v", op, got)
		}
	}
}

// Exercise the real signed manifest and inventory checks on every OS. The
// portable worker never executes the fixture or calls the system installer.
func signedWorker(t *testing.T) worker {
	t.Helper()
	home := isolateHome(t)
	pub, key, err := ed25519.GenerateKey(nil)
	if err != nil {
		t.Fatal(err)
	}
	const name = "a-sports-app-1.10.0-linux-x86_64.AppImage"
	src := t.TempDir()
	archive := filepath.Join(src, name)
	pkg := []byte("offline test package")
	sum := sha256.Sum256(pkg)
	inv := []byte(fmt.Sprintf(`{"format":1,"archive":%q,"version":"1.10.0","sha256":"%x","files":{
 "usr/bin/a-sports-app":{"bytes":1,"sha256":"%x"},
 "usr/bin/a-sports-audio":{"bytes":1,"sha256":"%x"}}}`, name, sum, sum, sum))
	writeFixture(t, archive, pkg)
	writeFixture(t, archive+".inventory.json", inv)
	manifest, err := releaseupdate.Sign(key, []string{archive})
	if err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(src, "update.json")
	writeFixture(t, path, manifest)
	w := worker{key: base64.StdEncoding.EncodeToString(pub), version: "1.9.0", target: "linux-x86_64", root: filepath.Join(home, "updates"), kind: "portable"}
	w.check = func(_ context.Context, key, version, target string) (releaseupdate.Release, error) {
		return releaseupdate.ReadStaged(path, key, version, target)
	}
	w.download = func(_ context.Context, r releaseupdate.Release, root string) (string, error) {
		if root != w.root || r.Archive != name {
			t.Fatal("unexpected download", root, r.Archive)
		}
		stage, err := os.MkdirTemp(root, ".update-download-")
		if err != nil {
			return "", err
		}
		file := filepath.Join(stage, name)
		writeFixture(t, file, pkg)
		writeFixture(t, file+".inventory.json", inv)
		writeFixture(t, filepath.Join(stage, "update.json"), manifest)
		return file, nil
	}
	return w
}

func expect(t *testing.T, w worker, op, expected, state string) Result {
	t.Helper()
	got := w.run(t.Context(), op, expected, "")
	if got.Kind != w.kind || got.State != state {
		t.Fatalf("%s: got %+v, want %s", op, got, state)
	}
	if state == "available" || state == "staged" {
		if got.Version != "1.10.0" {
			t.Fatalf("wrong offer: %+v", got)
		}
	} else if got.Version != "" {
		t.Fatalf("unexpected offer: %+v", got)
	}
	if state == "staged" {
		if got.Folder != filepath.Join(w.root, "ready") {
			t.Fatalf("wrong staging directory: %+v", got)
		}
	} else if got.Folder != "" {
		t.Fatalf("unexpected package folder: %+v", got)
	}
	return got
}

func TestFreshOfferRequired(t *testing.T) {
	w := signedWorker(t)
	if got := Run(t.Context(), "", w.version, "check", "", ""); got.State != "unconfigured" {
		t.Fatal(got)
	}
	w.download = func(context.Context, releaseupdate.Release, string) (string, error) {
		t.Fatal("downloaded without a matching offer")
		return "", nil
	}
	expect(t, w, "status", "", "idle")
	expect(t, w, "check", "", "available")
	expect(t, w, "download", "1.9.1", "available")
	expect(t, w, "download", "", "available")
	w.version = "1.10.0"
	expect(t, w, "check", "", "current")
	w.version = "2.0.0"
	expect(t, w, "download", "1.10.0", "current")
	w.target = "macos-arm64"
	expect(t, w, "check", "", "missing")
	w.kind = "external"
	w.check = nil
	expect(t, w, "check", "", "idle")
	expect(t, w, "download", "1.10.0", "idle")
	if _, err := os.Stat(w.root); !os.IsNotExist(err) {
		t.Fatal("check created staging files", err)
	}
}

func TestIsolatedWorkerStatus(t *testing.T) {
	w := signedWorker(t)
	for _, op := range []string{"status", "recover"} {
		if got := Run(t.Context(), w.key, w.version, op, "", ""); got.State != "idle" {
			t.Errorf("%s in a fresh home: %+v", op, got)
		}
	}
}

func TestRejectInvalidStagingDirectories(t *testing.T) {
	w := signedWorker(t)
	writeFixture(t, w.root, []byte("not a directory"))
	expect(t, w, "status", "", "error")
	expect(t, w, "download", "1.10.0", "error")
	if err := os.Remove(w.root); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(w.root, 0700); err != nil {
		t.Fatal(err)
	}
	writeFixture(t, filepath.Join(w.root, "ready"), []byte("not a directory"))
	expect(t, w, "status", "", "error")
	expect(t, w, "verify", "1.10.0", "error")
}

func TestOfflineStaging(t *testing.T) {
	w := signedWorker(t)
	offer := expect(t, w, "check", "", "available")
	staged := expect(t, w, "download", offer.Version, "staged")
	w.check = func(context.Context, string, string, string) (releaseupdate.Release, error) {
		return releaseupdate.Release{}, errors.New("offline")
	}
	expect(t, w, "check", "", "error")
	expect(t, w, "download", offer.Version, "error")
	w.check = nil
	w.download = nil
	if got := expect(t, w, "status", "", "staged"); got != staged {
		t.Fatal("lost verified package while offline")
	}
	expect(t, w, "verify", offer.Version, "staged")
	expect(t, w, "verify", "1.9.1", "error")
	expect(t, w, "apply", "1.9.1", "error")
	expect(t, w, "apply", offer.Version, "deferred")
	w.kind = "managed"
	expect(t, w, "apply", offer.Version, "deferred") // no trusted recorder directory
	w.version = "2.0.0"
	expect(t, w, "status", "", "idle")
	expect(t, w, "verify", offer.Version, "error")
	expect(t, w, "apply", offer.Version, "error")
	w.version = "1.9.0"
	w.target = "macos-arm64"
	expect(t, w, "status", "", "idle")
	w.target = "linux-x86_64"
	pub, _, err := ed25519.GenerateKey(nil)
	if err != nil {
		t.Fatal(err)
	}
	w.key = base64.StdEncoding.EncodeToString(pub)
	expect(t, w, "status", "", "error")
	expect(t, w, "apply", offer.Version, "error")
}

func TestCorruptStagedFiles(t *testing.T) {
	for _, name := range []string{"update.json", "a-sports-app-1.10.0-linux-x86_64.AppImage", "a-sports-app-1.10.0-linux-x86_64.AppImage.inventory.json"} {
		t.Run(name, func(t *testing.T) {
			w := signedWorker(t)
			staged := expect(t, w, "download", "1.10.0", "staged")
			writeFixture(t, filepath.Join(staged.Folder, name), []byte("corrupt"))
			w.check = nil
			for _, op := range []string{"status", "verify", "apply"} {
				expect(t, w, op, staged.Version, "error")
			}
		})
	}
}

func TestPromotionAndCleanup(t *testing.T) {
	w := signedWorker(t)
	ready := expect(t, w, "download", "1.10.0", "staged")
	sentinel := filepath.Join(ready.Folder, "old")
	writeFixture(t, sentinel, []byte("old"))
	download := w.download
	for _, damaged := range []string{"archive", "update.json"} {
		w.download = func(ctx context.Context, r releaseupdate.Release, root string) (string, error) {
			path, err := download(ctx, r, root)
			if err != nil {
				return "", err
			}
			bad := path
			if damaged == "update.json" {
				bad = filepath.Join(filepath.Dir(path), damaged)
			}
			writeFixture(t, bad, []byte("incomplete"))
			return path, nil
		}
		expect(t, w, "download", ready.Version, "error")
		expect(t, w, "status", "", "staged")
		if _, err := os.Stat(sentinel); err != nil {
			t.Fatalf("damaged %s replaced ready package", damaged)
		}
	}
	w.download = download
	expect(t, w, "download", ready.Version, "staged")
	if _, err := os.Stat(sentinel); !os.IsNotExist(err) {
		t.Fatal("old stage survived successful promotion")
	}
	if err := promote(filepath.Join(w.root, "nonexistent"), ready.Folder); err == nil {
		t.Fatal("promoted missing package")
	}
	expect(t, w, "status", "", "staged")
	entries, err := os.ReadDir(w.root)
	if err != nil || len(entries) != 1 || entries[0].Name() != "ready" {
		t.Fatal("partial download or backup left behind", entries, err)
	}
}
