package appupdate

import (
	"context"
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/base64"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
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

// Exercise the actual host archive produced by the packaging job. Only the
// transport is substituted. The worker must recognize the target, stage the
// pair, and verify it again after a new invocation with no network access.
func TestPackagedUpdate(t *testing.T) {
	archive := os.Getenv("SPORTS_TEST_UPDATE_ARCHIVE")
	if archive == "" {
		t.Skip("no host package supplied")
	}
	home := isolateHome(t)
	pub, key, err := ed25519.GenerateKey(nil)
	if err != nil {
		t.Fatal(err)
	}
	manifest, err := releaseupdate.Sign(key, []string{archive})
	if err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(home, "update.json")
	writeFixture(t, path, manifest)
	cache, err := os.UserCacheDir()
	if err != nil || !filepath.IsAbs(cache) {
		t.Fatal("missing isolated cache", err)
	}
	w := worker{key: base64.StdEncoding.EncodeToString(pub), version: "0.0.0", target: releaseupdate.Target(),
		root: filepath.Join(cache, "a-sports-app", "updates"), kind: "portable"}
	w.check = func(_ context.Context, key, version, target string) (releaseupdate.Release, error) {
		return releaseupdate.ReadStaged(path, key, version, target)
	}
	w.download = func(_ context.Context, r releaseupdate.Release, root string) (string, error) {
		stage, err := os.MkdirTemp(root, ".update-download-")
		if err != nil {
			return "", err
		}
		writeFixture(t, filepath.Join(stage, "update.json"), manifest)
		file := filepath.Join(stage, r.Archive)
		for _, suffix := range []string{"", ".inventory.json"} {
			src, err := os.Open(archive + suffix)
			if err != nil {
				return "", err
			}
			defer src.Close()
			dest, err := os.Create(file + suffix)
			if err != nil {
				return "", err
			}
			_, err = io.Copy(dest, src)
			if err = errors.Join(err, dest.Close()); err != nil {
				return "", err
			}
		}
		return file, nil
	}
	offer := w.run(t.Context(), "check", "", "")
	if offer.State != "available" || offer.Version == "" {
		t.Fatalf("missing offer for %s: %+v", w.target, offer)
	}
	staged := w.run(t.Context(), "download", offer.Version, "")
	if staged.State != "staged" || staged.Version != offer.Version {
		t.Fatalf("staging failed: %+v", staged)
	}
	for _, op := range []string{"status", "verify"} {
		if got := Run(t.Context(), w.key, w.version, op, offer.Version, ""); got != staged {
			t.Fatalf("%s did not recover the package: %+v", op, got)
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
