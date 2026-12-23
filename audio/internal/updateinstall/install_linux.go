//go:build linux && amd64

// Package updateinstall activates verified releases in the per-user layout
// maintained by tools/install_linux.py. It never initializes an installation.
package updateinstall

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"syscall"
)

const journal = ".update-pending.json"

var unmanaged = errors.New("not an active managed Linux installation")
var shellSafe = regexp.MustCompile(`^[a-zA-Z0-9_@%+=:,./-]+$`)

type layout struct{ root, launcher, exe string }
type selection struct{ Current, Previous string }
type pending struct {
	Before selection
	Target string
}

func owned(i os.FileInfo) bool {
	return i.Sys().(*syscall.Stat_t).Uid == uint32(os.Geteuid()) && i.Mode()&(0022|os.ModeSetuid|os.ModeSetgid) == 0
}

func systemLayout() layout {
	home, err := os.UserHomeDir()
	exe, exeErr := os.Executable()
	if err != nil || exeErr != nil || !filepath.IsAbs(home) || home == "/" || strings.ContainsAny(home, "\r\n") {
		return layout{}
	}
	return layout{filepath.Join(home, ".local/opt/a-sports-app"), filepath.Join(home, ".local/bin/a-sports-app"), exe}
}

func (l layout) active() (string, error) {
	if l.root == "" {
		return "", unmanaged
	}
	current, err := os.Readlink(filepath.Join(l.root, "current"))
	if err != nil || !digest.MatchString(current) || l.exe != filepath.Join(l.root, current, helper) {
		return "", unmanaged
	}
	local := filepath.Dir(filepath.Dir(l.root))
	for _, dir := range []string{filepath.Dir(local), local, filepath.Dir(l.root), l.root, filepath.Dir(l.launcher), filepath.Join(l.root, current)} {
		i, err := os.Lstat(dir)
		if err != nil || !i.IsDir() || !owned(i) {
			return "", unmanaged
		}
	}
	run := filepath.Join(l.root, "current/AppRun")
	if !shellSafe.MatchString(run) {
		run = "'" + strings.ReplaceAll(run, "'", "'\"'\"'") + "'"
	}
	b, err := read(l.launcher, 8192)
	if err != nil || string(b) != "#!/bin/sh\nexec "+run+" \"$@\"\n" || syscall.Access(l.launcher, 1) != nil {
		return "", unmanaged
	}
	return current, nil
}

func (l layout) verifyInstalled(ctx context.Context, name string) error {
	raw, err := read(filepath.Join(l.root, name+".json"), inventoryLimit)
	if err != nil {
		return err
	}
	report, err := parseInventory(raw, name)
	if err != nil {
		return err
	}
	return report.verify(ctx, filepath.Join(l.root, name))
}

// Managed only accepts the helper running from the selected, intact release.
func Managed() bool { return systemLayout().managed() }

func (l layout) managed() bool {
	name, err := l.active()
	return err == nil && l.verifyInstalled(context.Background(), name) == nil
}

func (l layout) lock() (*os.File, error) {
	f, err := regular(filepath.Join(l.root, ".install.lock"))
	if err != nil {
		return nil, err
	}
	if err = syscall.Flock(int(f.Fd()), syscall.LOCK_EX|syscall.LOCK_NB); err != nil {
		f.Close()
		return nil, err
	}
	return f, nil
}

func (l layout) selected() (selection, error) {
	var s selection
	for key, v := range map[string]*string{"current": &s.Current, "previous": &s.Previous} {
		name, err := os.Readlink(filepath.Join(l.root, key))
		if key == "previous" && errors.Is(err, os.ErrNotExist) {
			continue
		}
		if err != nil || !digest.MatchString(name) {
			return s, fmt.Errorf("invalid %s link", key)
		}
		i, err := os.Lstat(filepath.Join(l.root, name))
		if err != nil || !i.IsDir() || !owned(i) {
			return s, fmt.Errorf("invalid %s directory", key)
		}
		*v = name
	}
	return s, nil
}

func (l layout) sync() error {
	d, err := os.Open(l.root)
	if err != nil {
		return err
	}
	defer d.Close()
	return d.Sync()
}

func (l layout) write(name string, b []byte) error {
	f, err := os.CreateTemp(l.root, ".meta-")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	_, err = f.Write(b)
	if err = errors.Join(err, f.Sync(), f.Close()); err != nil {
		return err
	}
	if err = os.Rename(f.Name(), filepath.Join(l.root, name)); err != nil {
		return err
	}
	return l.sync()
}

func (l layout) point(key, name string) error {
	path := filepath.Join(l.root, key)
	if name == "" {
		if err := os.Remove(path); err != nil {
			return err
		}
	} else {
		tmp, err := os.MkdirTemp(l.root, ".switch-")
		if err != nil {
			return err
		}
		defer os.RemoveAll(tmp)
		link := filepath.Join(tmp, "link")
		if err = os.Symlink(name, link); err != nil {
			return err
		}
		if err = os.Rename(link, path); err != nil {
			return err
		}
	}
	return l.sync()
}

func (l layout) clear() error {
	if err := os.Remove(filepath.Join(l.root, journal)); err != nil {
		return err
	}
	return l.sync()
}

// The only reachable intermediate state is previous=old, current=old.
// Undo in reverse order so recovery itself can be interrupted and retried.
func (l layout) restore(ctx context.Context, p pending) error {
	s, err := l.selected()
	if err != nil {
		return err
	}
	old := p.Before
	if !digest.MatchString(old.Current) || !digest.MatchString(p.Target) || old.Current == p.Target ||
		(old.Previous != "" && !digest.MatchString(old.Previous)) ||
		(s != old && s != (selection{old.Current, old.Current}) && s != (selection{p.Target, old.Current})) {
		return errors.New("installation changed since interrupted update")
	}
	if err = l.verifyInstalled(ctx, old.Current); err != nil {
		return fmt.Errorf("rollback verification: %w", err)
	}
	if s.Current != old.Current {
		if err = l.point("current", old.Current); err != nil {
			return err
		}
	}
	if s.Previous != old.Previous {
		if old.Previous != "" {
			if err = l.verifyInstalled(ctx, old.Previous); err != nil {
				return err
			}
		}
		if err = l.point("previous", old.Previous); err != nil {
			return err
		}
	}
	return l.clear()
}

// Recover restores an interrupted transaction. A live installer, an unmanaged
// helper or an absent journal requires no action.
func Recover(ctx context.Context) (bool, error) { return systemLayout().recover(ctx) }

func (l layout) recover(ctx context.Context) (bool, error) {
	if _, err := l.active(); err != nil {
		return false, nil
	}
	bpath := filepath.Join(l.root, journal)
	if _, err := os.Lstat(bpath); errors.Is(err, os.ErrNotExist) {
		return false, nil
	}
	lock, err := l.lock()
	if errors.Is(err, syscall.EWOULDBLOCK) {
		return false, nil
	}
	if err != nil {
		return false, err
	}
	defer lock.Close()
	if _, err = l.active(); err != nil {
		return false, err
	}
	b, err := read(bpath, 4096)
	if errors.Is(err, os.ErrNotExist) {
		return false, nil
	}
	if err != nil {
		return false, err
	}
	var p pending
	if err = json.Unmarshal(b, &p); err != nil {
		return false, err
	}
	err = l.restore(ctx, p)
	return err == nil, err
}

// Apply receives both SHA-256 pins from the authenticated release. launch must
// monitor readiness and stop a failed child before returning an error.
func Apply(ctx context.Context, archive, archiveSHA, inventorySHA string, launch func(context.Context, string) error) error {
	return systemLayout().apply(ctx, archive, archiveSHA, inventorySHA, launch)
}

func (l layout) apply(ctx context.Context, archive, sha, inventorySHA string, launch func(context.Context, string) error) (err error) {
	if _, err = l.active(); err != nil {
		return err
	}
	lock, err := l.lock()
	if err != nil {
		return fmt.Errorf("installation lock: %w", err)
	}
	defer lock.Close()
	if _, err = os.Lstat(filepath.Join(l.root, journal)); !errors.Is(err, os.ErrNotExist) {
		return errors.New("previous update requires recovery")
	}
	active, err := l.active()
	if err != nil {
		return err
	}
	old, err := l.selected()
	if err != nil {
		return err
	}
	if active != old.Current || old.Current == sha || launch == nil {
		return errors.New("invalid update request")
	}
	if err = l.verifyInstalled(ctx, active); err != nil {
		return err
	}
	if old.Previous != "" && old.Previous != active {
		if err = l.verifyInstalled(ctx, old.Previous); err != nil {
			return fmt.Errorf("previous installation: %w", err)
		}
	}
	if err = l.stage(ctx, archive, sha, inventorySHA); err != nil {
		return err
	}
	if check, e := l.selected(); e != nil || check != old {
		return errors.New("installation changed during staging")
	}
	if _, err = l.active(); err != nil {
		return err
	}
	if err = ctx.Err(); err != nil {
		return err
	}
	p := pending{old, sha}
	b, err := json.Marshal(p)
	if err != nil {
		return err
	}
	if err = l.write(journal, b); err != nil {
		return err
	}
	ready := false
	defer func() {
		if err != nil && !ready {
			if rollback := l.restore(context.Background(), p); rollback != nil {
				err = errors.Join(err, fmt.Errorf("restore previous installation: %w", rollback))
			}
		}
	}()
	if err = l.point("previous", active); err != nil {
		return err
	}
	if err = l.point("current", sha); err != nil {
		return err
	}
	if err = launch(ctx, filepath.Join(l.root, sha, gui)); err != nil {
		return err
	}
	// The callback has handed ownership to a running GUI. Never change
	// its installation underneath it, even if journal cleanup fails.
	ready = true
	return l.clear()
}
