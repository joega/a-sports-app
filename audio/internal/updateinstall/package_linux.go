//go:build linux && amd64

package updateinstall

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"syscall"
)

const (
	gui            = "usr/bin/a-sports-app"
	helper         = "usr/bin/a-sports-audio"
	desktop        = "a-sports-app.desktop"
	icon           = "a-sports-app.png"
	inventoryLimit = 8 << 20
)

var digest = regexp.MustCompile("^[0-9a-f]{64}$")
var version = regexp.MustCompile(`^[0-9]+\.[0-9]+\.[0-9]+$`)

type entry struct {
	Link string `json:"link"`
	SHA  string `json:"sha256"`
	Size *int64 `json:"bytes"`
}

type inventory struct {
	Format  int              `json:"format"`
	Archive string           `json:"archive"`
	SHA     string           `json:"sha256"`
	Version string           `json:"version"`
	Files   map[string]entry `json:"files"`
}

func parseInventory(raw []byte, sha string) (inventory, error) {
	var report inventory
	if json.Unmarshal(raw, &report) != nil || report.Format != 1 || report.SHA != sha ||
		!digest.MatchString(sha) || !version.MatchString(report.Version) ||
		report.Archive != "a-sports-app-"+report.Version+"-linux-x86_64.AppImage" {
		return report, errors.New("invalid Linux package inventory")
	}
	return report, nil
}

func regular(path string) (*os.File, error) {
	f, err := os.OpenFile(path, os.O_RDONLY|syscall.O_NOFOLLOW|syscall.O_NONBLOCK, 0)
	if err != nil {
		return nil, err
	}
	info, err := f.Stat()
	if err != nil || !info.Mode().IsRegular() || !owned(info) || info.Sys().(*syscall.Stat_t).Nlink != 1 {
		f.Close()
		return nil, fmt.Errorf("unsafe installation file %s", path)
	}
	return f, nil
}

func read(path string, limit int64) ([]byte, error) {
	f, err := regular(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	b, err := io.ReadAll(io.LimitReader(f, limit+1))
	if int64(len(b)) > limit {
		return nil, errors.New("installation file exceeds size limit")
	}
	return b, err
}

func hashFile(ctx context.Context, path string, dst io.Writer, expected string) error {
	f, err := regular(path)
	if err != nil {
		return err
	}
	defer f.Close()
	h := sha256.New()
	out := io.MultiWriter(h, dst)
	for {
		if err := ctx.Err(); err != nil {
			return err
		}
		_, err = io.CopyN(out, f, 1<<20)
		if err == io.EOF {
			break
		}
		if err != nil {
			return err
		}
	}
	if hex.EncodeToString(h.Sum(nil)) != expected {
		return fmt.Errorf("digest mismatch for %s", filepath.Base(path))
	}
	return nil
}

// verify mirrors bin/package_review.py's inventory. WalkDir never follows links.
// os.Root also rejects a link that traverses outside the tree and back in.
func (r inventory) verify(ctx context.Context, tree string) error {
	base, err := os.Lstat(tree)
	if err != nil || !base.IsDir() || !owned(base) {
		return errors.New("unsafe installation tree")
	}
	root, err := os.OpenRoot(tree)
	if err != nil {
		return err
	}
	defer root.Close()
	count := 0
	err = filepath.WalkDir(tree, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if err := ctx.Err(); err != nil {
			return err
		}
		info, err := d.Info()
		if err != nil {
			return err
		}
		if d.IsDir() && owned(info) {
			return nil
		}
		name, err := filepath.Rel(tree, path)
		if err != nil {
			return err
		}
		e, ok := r.Files[name]
		if !ok {
			return fmt.Errorf("unexpected file %s", name)
		}
		count++
		if d.Type() == os.ModeSymlink && e.Link != "" && e.Size == nil && e.SHA == "" {
			target, err := os.Readlink(path)
			resolved, statErr := root.Stat(name)
			if err != nil || target != e.Link || statErr != nil || os.SameFile(resolved, base) {
				return fmt.Errorf("invalid package link %s", name)
			}
			return nil
		}
		if !info.Mode().IsRegular() || e.Link != "" || e.Size == nil || *e.Size != info.Size() {
			return fmt.Errorf("invalid package entry %s", name)
		}
		return hashFile(ctx, path, io.Discard, e.SHA)
	})
	if err != nil {
		return err
	}
	if count != len(r.Files) {
		return errors.New("missing package files")
	}
	for _, name := range []string{"AppRun", gui, helper, desktop, icon} {
		info, err := root.Lstat(name)
		if err != nil || !info.Mode().IsRegular() || (name != desktop && name != icon && info.Mode()&0100 == 0) {
			return fmt.Errorf("invalid required file %s", name)
		}
	}
	entry, err := read(filepath.Join(tree, desktop), 16384)
	if err != nil || !strings.Contains("\n"+string(entry)+"\n", "\nX-AppVersion="+r.Version+"\n") {
		return errors.New("desktop version differs from package inventory")
	}
	return nil
}

func (l layout) stage(ctx context.Context, archive, sha, inventorySHA string) error {
	raw, err := read(archive+".inventory.json", inventoryLimit)
	if err != nil {
		return err
	}
	if fmt.Sprintf("%x", sha256.Sum256(raw)) != inventorySHA {
		return errors.New("inventory digest mismatch")
	}
	report, err := parseInventory(raw, sha)
	if err != nil || filepath.Base(archive) != report.Archive {
		return errors.New("unexpected AppImage inventory")
	}
	work, err := os.MkdirTemp(l.root, ".update-")
	if err != nil {
		return err
	}
	defer os.RemoveAll(work)
	// Never execute a caller-controlled path after checking its contents.
	image := filepath.Join(work, report.Archive)
	f, err := os.OpenFile(image, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0700)
	if err != nil {
		return err
	}
	err = hashFile(ctx, archive, f, sha)
	if err = errors.Join(err, f.Close()); err != nil {
		return err
	}
	dest := filepath.Join(l.root, sha)
	_, err = os.Lstat(dest)
	if errors.Is(err, os.ErrNotExist) {
		cmd := exec.CommandContext(ctx, image, "--appimage-extract")
		cmd.Dir = work
		cmd.Env = []string{"PATH=/usr/bin:/bin"}
		if err := cmd.Run(); err != nil {
			return fmt.Errorf("AppImage extraction: %w", err)
		}
		tree := filepath.Join(work, "squashfs-root")
		if err := report.verify(ctx, tree); err != nil {
			return err
		}
		if err := os.Rename(tree, dest); err != nil {
			return err
		}
	} else if err != nil {
		return err
	} else if err := report.verify(ctx, dest); err != nil {
		return err
	}
	meta := filepath.Join(l.root, sha+".json")
	if _, err := os.Lstat(meta); !errors.Is(err, os.ErrNotExist) {
		// Python rewrites the inventory with different JSON whitespace.
		if _, err := read(meta, inventoryLimit); err != nil {
			return err
		}
	}
	return l.write(sha+".json", raw)
}
