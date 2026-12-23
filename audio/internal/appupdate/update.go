// Package appupdate is the short-lived update worker. It does not share a
// decoder, the audio protocol, or a running recorder with network downloads.
package appupdate

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"time"

	"github.com/joega/a-sports-app/audio/internal/recording"
	"github.com/joega/a-sports-app/audio/internal/releaseupdate"
	"github.com/joega/a-sports-app/audio/internal/updateinstall"
)

type Result struct {
	State   string `json:"state"`
	Kind    string `json:"kind"`
	Version string `json:"version,omitempty"`
	Folder  string `json:"folder,omitempty"`
}

func installKind() string {
	if updateinstall.Managed() {
		return "managed"
	}
	exe, err := os.Executable()
	if err != nil || releaseupdate.Target() == "" {
		return "external"
	}
	if runtime.GOOS == "linux" {
		home, _ := os.UserHomeDir()
		for _, prefix := range []string{"/usr/", "/opt/", "/nix/", "/snap/", "/app/", filepath.Join(home, ".local/opt/a-sports-app") + "/"} {
			if strings.HasPrefix(exe, prefix) {
				return "external"
			}
		}
	}
	return "portable"
}

type worker struct {
	key, version, target, root, kind string
	check                            func(context.Context, string, string, string) (releaseupdate.Release, error)
	download                         func(context.Context, releaseupdate.Release, string) (string, error)
}

func Run(ctx context.Context, key, version, op, expected, library string) Result {
	if !releaseupdate.ValidPublicKey(key) {
		return Result{State: "unconfigured", Kind: "portable"}
	}
	if op == "recover" {
		recovered, err := updateinstall.Recover(ctx)
		if err != nil {
			return Result{State: "error"}
		}
		if recovered {
			return Result{State: "recovered"}
		}
		return Result{State: "idle"}
	}
	cache, err := os.UserCacheDir()
	if err != nil || !filepath.IsAbs(cache) {
		return Result{State: "error", Kind: "portable"}
	}
	w := worker{key, version, releaseupdate.Target(), filepath.Join(cache, "a-sports-app", "updates"), installKind(), releaseupdate.Check, releaseupdate.Download}
	return w.run(ctx, op, expected, library)
}

func (w worker) run(ctx context.Context, op, expected, library string) Result {
	result := Result{Kind: w.kind, State: "error"}
	if w.kind == "external" {
		result.State = "idle"
		return result
	}
	ready := filepath.Join(w.root, "ready")
	if info, err := os.Lstat(w.root); err == nil && !info.IsDir() {
		return result
	}
	switch op {
	case "status", "verify", "apply":
		info, err := os.Lstat(ready)
		if errors.Is(err, os.ErrNotExist) && op == "status" {
			result.State = "idle"
			return result
		}
		if err != nil || !info.IsDir() {
			return result
		}
		release, err := releaseupdate.ReadStaged(filepath.Join(ready, "update.json"), w.key, w.version, w.target)
		if err != nil {
			return result
		}
		if !release.Available {
			if op == "status" {
				result.State = "idle"
			}
			return result
		}
		file := filepath.Join(ready, release.Archive)
		if op != "status" && expected != release.Version || releaseupdate.VerifyStaged(file, release) != nil {
			return result
		}
		if op != "apply" {
			result.State, result.Version, result.Folder = "staged", release.Version, ready
			return result
		}
		if w.kind != "managed" || !recording.UpgradeSafe(library, time.Now()) {
			result.State = "deferred"
			return result
		}
		started := false
		err = updateinstall.Apply(ctx, file, release.ArchiveSHA, release.InventorySHA, func(ctx context.Context, app string) error {
			if !recording.UpgradeSafe(library, time.Now()) {
				return errors.New("recorder became busy")
			}
			if err := launch(ctx, app, release.Version); err != nil {
				return err
			}
			started = true
			return nil
		})
		if started {
			result.State = "started"
		} else if err != nil && updateinstall.Managed() {
			result.State = "restored"
		}
	case "check", "download":
		release, err := w.check(ctx, w.key, w.version, w.target)
		if err != nil {
			return result
		}
		if release.Version == "" {
			result.State = "missing"
			return result
		}
		if !release.Available {
			result.State = "current"
			return result
		}
		if op == "check" || expected != release.Version {
			// An updated release between the offer and the button click
			// must be presented again before any package is downloaded.
			result.State, result.Version = "available", release.Version
			return result
		}
		if os.MkdirAll(w.root, 0700) != nil {
			return result
		}
		file, err := w.download(ctx, release, w.root)
		if err != nil {
			return result
		}
		stage := filepath.Dir(file)
		defer os.RemoveAll(stage)
		saved, err := releaseupdate.ReadStaged(filepath.Join(stage, "update.json"), w.key, w.version, w.target)
		if err != nil || saved.Version != release.Version || saved.ArchiveSHA != release.ArchiveSHA ||
			saved.InventorySHA != release.InventorySHA || releaseupdate.VerifyStaged(file, saved) != nil {
			return result
		}
		// Only a complete, verified directory becomes visible. An interrupted
		// download can never be mistaken for the next launch candidate.
		if err = promote(stage, ready); err != nil {
			return result
		}
		result.State, result.Version, result.Folder = "staged", release.Version, ready
	}
	return result
}

func promote(stage, ready string) error {
	if _, err := os.Lstat(ready); errors.Is(err, os.ErrNotExist) {
		return os.Rename(stage, ready)
	}
	prev, err := os.MkdirTemp(filepath.Dir(ready), ".prior-")
	if err != nil {
		return err
	}
	old := filepath.Join(prev, "ready")
	if err = os.Rename(ready, old); err != nil {
		os.Remove(prev)
		return err
	}
	if err = os.Rename(stage, ready); err != nil {
		if os.Rename(old, ready) == nil {
			os.Remove(prev)
		}
		return err
	}
	return os.RemoveAll(prev)
}
