package recording

// Adapted from Yakker internal/recording/background_refresh_linux.go. Compare
// running executables, even when a deployment has already replaced their paths.
import (
	"context"
	"crypto/sha256"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"sync"
	"time"

	"golang.org/x/sys/unix"
)

var serviceDigest = sync.OnceValue(func() string {
	f, err := os.Open("/proc/self/exe")
	if err != nil {
		return ""
	}
	defer f.Close()
	hash := sha256.New()
	if _, err := io.Copy(hash, f); err != nil {
		return ""
	}
	return fmt.Sprintf("%x", hash.Sum(nil))
})

// The caller holds login-recorder.lock. Keep the unit, opt-in and index in
// place. Only the executable is exchanged, and only after the idle handoff.
func updateLogin(ctx context.Context, dir string) error {
	state := (remoteStore{dir}).Snapshot()
	if !state.Available || serviceDigest() == "" {
		return errors.New("Cannot verify the login recorder. Refresh and retry.")
	}
	if state.ActiveCount != 0 {
		return ErrRecorderBusy
	}
	if !state.LoginUpdateAvailable {
		return nil
	}
	home := filepath.Join(dir, "login-recorder")
	binary := filepath.Join(home, "a-sports-audio")
	if ownedDirectory(home, 0077) != nil {
		return errors.New("Check the login recorder folder permissions.")
	}
	current, err := openMetadataFile(binary, 128<<20)
	if err != nil {
		return errors.New("Cannot safely back up the login recorder.")
	}
	current.Close()
	stage, err := stageRecorder(home)
	if err != nil {
		return errors.New("Cannot prepare the recorder update. Check free space and permissions.")
	}
	// After exchange the staged path holds the rollback copy. Leave it
	// intact if restoration itself fails.
	previous := false
	defer func() {
		if !previous {
			_ = os.Remove(stage)
		}
	}()
	if err := ctx.Err(); err != nil {
		return err
	}
	if err := StopIdle(dir); err != nil {
		return err
	}
	unit := loginName(dir)
	control, err := lockFile(dir, "recordings.lock")
	if err != nil {
		return ErrRecorderOwned
	}
	if err = userUnit(ctx, "stop", unit); err == nil {
		err = unix.Renameat2(unix.AT_FDCWD, stage, unix.AT_FDCWD, binary, unix.RENAME_EXCHANGE)
		previous = err == nil
	}
	control.Close()
	if err == nil {
		err = userUnit(ctx, "start", unit)
	}
	if err == nil {
		err = waitLogin(ctx, dir, serviceDigest())
	}
	if err == nil {
		previous = false
		return nil
	}

	// A timeout may mean the replacement is already capturing. Never stop
	// a disconnected or busy owner to force rollback.
	recovery, cancel := context.WithTimeout(context.WithoutCancel(ctx), 15*time.Second)
	defer cancel()
	if previous {
		if errors.Is(StopIdle(dir), ErrRecorderBusy) {
			return ErrRecorderBusy
		}
		control, lockErr := lockFile(dir, "recordings.lock")
		if lockErr != nil {
			return errors.New("Cannot confirm an idle recorder for rollback. Refresh and retry.")
		}
		stopErr := userUnit(recovery, "stop", unit)
		restoreErr := os.Rename(stage, binary)
		control.Close()
		if restoreErr != nil {
			return errors.New("Could not restore the previous recorder. Check storage permissions and retry.")
		}
		if stopErr != nil {
			return stopErr
		}
	}
	_ = userUnit(recovery, "reset-failed", unit)
	if userUnit(recovery, "start", unit) != nil || waitLogin(recovery, dir, "") != nil {
		return errors.New("Update failed. Previous recorder restored but unavailable. Retry to reconnect.")
	}
	return errors.New("Update failed. The previous recorder is running again.")
}
