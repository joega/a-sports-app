//go:build linux && amd64

package updateinstall

import (
	"context"
	"crypto/sha256"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"syscall"
	"testing"
)

const extract = `#!/bin/sh
set -eu
test "$1" = --appimage-extract
mkdir -p squashfs-root/usr/bin
cd squashfs-root
printf run >AppRun
printf gui >usr/bin/a-sports-app
printf audio >usr/bin/a-sports-audio
printf icon >a-sports-app.png
printf 'X-AppVersion=0.2.0\n' >a-sports-app.desktop
ln -s a-sports-app.png .DirIcon
chmod 755 AppRun usr/bin/*
`

func must(t *testing.T, err error) {
	t.Helper()
	if err != nil {
		t.Fatal(err)
	}
}

func sum(b []byte) string { return fmt.Sprintf("%x", sha256.Sum256(b)) }

func marshal(t *testing.T, v any) []byte {
	t.Helper()
	raw, err := json.Marshal(v)
	must(t, err)
	return raw
}

type fixture struct {
	layout
	archive, old, sha, inventorySHA string
}

func setup(t *testing.T, extra string) fixture {
	t.Helper()
	home := filepath.Join(t.TempDir(), "home directory")
	t.Setenv("HOME", home)
	l := systemLayout()
	must(t, os.MkdirAll(l.root, 0700))
	must(t, os.MkdirAll(filepath.Dir(l.launcher), 0700))
	must(t, os.WriteFile(l.launcher, []byte("#!/bin/sh\nexec '"+l.root+"/current/AppRun' \"$@\"\n"), 0755))
	must(t, os.WriteFile(filepath.Join(l.root, ".install.lock"), nil, 0600))
	old := sum([]byte("old"))
	tree := filepath.Join(l.root, old)
	l.exe = filepath.Join(tree, helper)
	must(t, os.MkdirAll(filepath.Join(tree, "usr/bin"), 0700))
	files := map[string]entry{".DirIcon": {Link: icon}}
	must(t, os.Symlink(icon, filepath.Join(tree, ".DirIcon")))
	for name, text := range map[string]string{"AppRun": "run", gui: "gui", helper: "audio", desktop: "X-AppVersion=0.2.0\n", icon: "icon"} {
		must(t, os.WriteFile(filepath.Join(tree, name), []byte(text), 0755))
		n := int64(len(text))
		files[name] = entry{Size: &n, SHA: sum([]byte(text))}
	}
	report := inventory{1, "a-sports-app-0.2.0-linux-x86_64.AppImage", old, "0.2.0", files}
	must(t, l.write(old+".json", marshal(t, report)))
	must(t, l.point("current", old))
	archive := filepath.Join(home, report.Archive)
	script := []byte(extract + extra)
	report.SHA = sum(script)
	raw := marshal(t, report)
	must(t, os.WriteFile(archive, script, 0600))
	must(t, os.WriteFile(archive+".inventory.json", raw, 0600))
	return fixture{l, archive, old, report.SHA, sum(raw)}
}

func (f fixture) run(t *testing.T, launch func(context.Context, string) error) error {
	t.Helper()
	return f.apply(t.Context(), f.archive, f.sha, f.inventorySHA, launch)
}

func (f fixture) check(t *testing.T, current, previous string) {
	t.Helper()
	got, err := f.selected()
	must(t, err)
	if got != (selection{current, previous}) {
		t.Fatalf("unexpected selectors %+v", got)
	}
}

func TestSwitchAndRollback(t *testing.T) {
	f := setup(t, "")
	if !f.managed() || Managed() {
		t.Fatal("only the active installed helper should qualify")
	}
	ctx, cancel := context.WithCancel(t.Context())
	defer cancel()
	failed := errors.New("readiness failed")
	err := f.apply(ctx, f.archive, f.sha, f.inventorySHA, func(ctx context.Context, path string) error {
		f.check(t, f.sha, f.old)
		if path != filepath.Join(f.root, f.sha, gui) {
			t.Fatal(path)
		}
		newHelper := f.layout
		newHelper.exe = filepath.Join(f.root, f.sha, helper)
		recovered, err := newHelper.recover(ctx)
		must(t, err)
		if recovered {
			t.Fatal("recovered live transaction")
		}
		cancel()
		return failed
	})
	if !errors.Is(err, failed) {
		t.Fatal(err)
	}
	f.check(t, f.old, "")
	must(t, f.run(t, func(context.Context, string) error { return nil }))
	f.check(t, f.sha, f.old)
	if f.managed() {
		t.Fatal("superseded helper still qualifies")
	}
	must(t, f.verifyInstalled(t.Context(), f.sha))
	if _, err := os.Lstat(filepath.Join(f.root, journal)); !errors.Is(err, os.ErrNotExist) {
		t.Fatal("journal left behind")
	}
}

func TestInterruptedSwitch(t *testing.T) {
	for _, step := range []int{0, 1, 2} {
		t.Run(fmt.Sprint(step), func(t *testing.T) {
			f := setup(t, "")
			must(t, f.stage(t.Context(), f.archive, f.sha, f.inventorySHA))
			// A previously staged version may already be the rollback target.
			must(t, f.point("previous", f.sha))
			must(t, f.write(journal, marshal(t, pending{selection{f.old, f.sha}, f.sha})))
			if step >= 1 {
				must(t, f.point("previous", f.old))
			}
			if step >= 2 {
				must(t, f.point("current", f.sha))
				f.exe = filepath.Join(f.root, f.sha, helper)
			}
			ok, err := f.recover(t.Context())
			must(t, err)
			if !ok {
				t.Fatal("no recovery")
			}
			f.check(t, f.old, f.sha)
			f.exe = filepath.Join(f.root, f.old, helper)
			ok, err = f.recover(t.Context())
			must(t, err)
			if ok {
				t.Fatal("repeated recovery")
			}
		})
	}
}

func TestInvalidJournal(t *testing.T) {
	f := setup(t, "")
	must(t, f.write(journal, marshal(t, pending{selection{f.old, "../../outside"}, f.sha})))
	if _, err := f.recover(t.Context()); err == nil {
		t.Fatal("accepted unsafe journal")
	}
	f.check(t, f.old, "")
}

func TestTamperedPackage(t *testing.T) {
	for name, extra := range map[string]string{
		"contents": "printf other >usr/bin/a-sports-audio",
		"mode":     "chmod -x AppRun",
		"surplus":  "touch other",
		"missing":  "rm .DirIcon",
		"link":     "ln -sfn AppRun .DirIcon",
		"extract":  "exit 1",
	} {
		t.Run(name, func(t *testing.T) {
			f := setup(t, extra)
			f.reject(t)
		})
	}
}

func (f fixture) reject(t *testing.T) {
	t.Helper()
	if err := f.run(t, func(context.Context, string) error { t.Fatal("launched rejected update"); return nil }); err == nil {
		t.Fatal("accepted update")
	}
	f.check(t, f.old, "")
}

func TestRefuseUnsafeUpdates(t *testing.T) {
	for _, reason := range []string{"archive", "inventory", "launcher", "inactive", "current tree", "staged link", "lock link", "modified staged tree"} {
		t.Run(reason, func(t *testing.T) {
			f := setup(t, "")
			switch reason {
			case "archive":
				must(t, os.WriteFile(f.archive, []byte(extract+"exit 0"), 0600))
			case "inventory":
				f.inventorySHA = strings.Repeat("0", 64)
			case "launcher":
				must(t, os.WriteFile(f.launcher, []byte("custom"), 0755))
			case "inactive":
				f.exe = "/usr/bin/a-sports-audio"
			case "current tree":
				must(t, os.WriteFile(f.exe, []byte("changed"), 0755))
			case "staged link":
				must(t, os.Symlink(f.old, filepath.Join(f.root, f.sha)))
			case "lock link":
				lock := filepath.Join(f.root, ".install.lock")
				must(t, os.Remove(lock))
				must(t, os.Symlink(f.launcher, lock))
			case "modified staged tree":
				must(t, f.stage(t.Context(), f.archive, f.sha, f.inventorySHA))
				must(t, os.Chmod(filepath.Join(f.root, f.sha, helper), 0644))
			}
			f.reject(t)
		})
	}
}

func TestInstallerLock(t *testing.T) {
	f := setup(t, "")
	lock, err := f.lock()
	must(t, err)
	defer lock.Close()
	err = f.run(t, func(context.Context, string) error { return nil })
	if !errors.Is(err, syscall.EWOULDBLOCK) {
		t.Fatal(err)
	}
	f.check(t, f.old, "")
}

func TestRecoveryPreservesJournalIfRollbackIsDamaged(t *testing.T) {
	f := setup(t, "")
	must(t, f.stage(t.Context(), f.archive, f.sha, f.inventorySHA))
	must(t, f.write(journal, marshal(t, pending{selection{f.old, ""}, f.sha})))
	must(t, f.point("previous", f.old))
	must(t, f.point("current", f.sha))
	oldHelper := f.exe
	f.exe = filepath.Join(f.root, f.sha, helper)
	must(t, os.WriteFile(oldHelper, []byte("wrong"), 0755))
	if ok, err := f.recover(t.Context()); err == nil || ok {
		t.Fatal("selected damaged previous installation")
	}
	f.check(t, f.sha, f.old)
	must(t, os.WriteFile(oldHelper, []byte("audio"), 0755))
	ok, err := f.recover(t.Context())
	must(t, err)
	if !ok {
		t.Fatal("missing pending recovery")
	}
	f.check(t, f.old, "")
}

func TestRejectEscapingLinksEvenWhenListed(t *testing.T) {
	f := setup(t, "")
	tree := filepath.Join(f.root, f.old)
	link := filepath.Join(tree, ".DirIcon")
	raw, err := os.ReadFile(tree + ".json")
	must(t, err)
	report, err := parseInventory(raw, f.old)
	must(t, err)
	for _, target := range []string{"../.install.lock", f.launcher, ".", "nonexistent"} {
		must(t, os.Remove(link))
		must(t, os.Symlink(target, link))
		report.Files[".DirIcon"] = entry{Link: target}
		if err := report.verify(t.Context(), tree); err == nil {
			t.Fatalf("unsafe link %s accepted", target)
		}
	}
}

func TestJournalCleanupFailureAfterReadiness(t *testing.T) {
	f := setup(t, "")
	err := f.run(t, func(context.Context, string) error {
		must(t, os.Remove(filepath.Join(f.root, journal)))
		return nil
	})
	if !errors.Is(err, os.ErrNotExist) {
		t.Fatal("cleanup error not reported", err)
	}
	f.check(t, f.sha, f.old)
}
