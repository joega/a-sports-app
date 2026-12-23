package main

import (
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"testing"

	"github.com/joega/a-sports-app/audio/internal/releaseupdate"
)

func TestKeysAndSigning(t *testing.T) {
	dir := t.TempDir()
	seed, pub, out := filepath.Join(dir, "seed"), filepath.Join(dir, "public"), filepath.Join(dir, "update.json")
	if err := generateKeys(seed, pub); err != nil {
		t.Fatal(err)
	}
	if err := generateKeys(seed, pub); err == nil {
		t.Fatal("overwrote key")
	}
	other := seed + ".other"
	if err := generateKeys(other, pub); err == nil {
		t.Fatal("overwrote existing pin")
	}
	if _, err := os.Stat(other); !os.IsNotExist(err) {
		t.Fatal("left partial keypair")
	}
	info, err := os.Stat(seed)
	if err != nil || runtime.GOOS != "windows" && info.Mode().Perm() != 0600 {
		t.Fatal("private key permissions", err)
	}
	data, err := os.ReadFile(pub)
	pin := strings.TrimSpace(string(data))
	if err != nil || !releaseupdate.ValidPublicKey(pin) {
		t.Fatal("invalid pin", err)
	}
	if err = sign(seed, out, nil); err == nil {
		t.Fatal("signed empty release")
	}

	// Optional smoke test using a local package already reviewed by package_review.py.
	if path := os.Getenv("SPORTS_TEST_UPDATE_ARCHIVE"); path != "" {
		if err = sign(seed, out, []string{path}); err != nil {
			t.Fatal(err)
		}
		if err = sign(seed, out, []string{path}); err == nil {
			t.Fatal("overwrote existing manifest")
		}
		r, err := releaseupdate.ReadStaged(out, pin, "0.0.0", releaseupdate.Target())
		if err != nil || !r.Available {
			t.Fatal("unusable signed package", err)
		}
		if err = releaseupdate.VerifyStaged(path, r); err != nil {
			t.Fatal(err)
		}
	}
}
