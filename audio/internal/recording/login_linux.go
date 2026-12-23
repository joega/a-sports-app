package recording

// Adapted from Yakker d1449db internal/recording/background_linux.go.
// Keep the executable and unit with the owning library, including when the
// window runs from a disposable deployment path. No root or linger required.
import (
	"context"
	"crypto/sha256"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"
)

func LoginSupported() bool {
	_, err := exec.LookPath("systemctl")
	runtime := os.Getenv("XDG_RUNTIME_DIR")
	return err == nil && filepath.IsAbs(runtime) && ownedDirectory(runtime, 0077) == nil
}

func loginName(dir string) string {
	digest := sha256.Sum256([]byte(dir))
	return fmt.Sprintf("a-sports-recorder-%x.service", digest[:12])
}

func userUnit(ctx context.Context, args ...string) error {
	err := exec.CommandContext(ctx, "systemctl", append([]string{"--user", "--no-ask-password"}, args...)...).Run()
	if err != nil {
		return fmt.Errorf("Cannot %s the login recorder. Check your systemd user session and retry.", args[0])
	}
	return nil
}

func unitArgument(path string) string {
	return `"` + strings.NewReplacer(`\`, `\\`, `"`, `\"`, "%", "%%").Replace(path) + `"`
}

func stageRecorder(home string) (string, error) {
	src, err := os.Open("/proc/self/exe")
	if err != nil {
		return "", err
	}
	defer src.Close()
	dest, err := os.CreateTemp(home, ".helper-*")
	if err != nil {
		return "", err
	}
	if _, err = io.Copy(dest, src); err == nil {
		err = dest.Chmod(0700)
	}
	if err == nil {
		err = dest.Sync()
	}
	if e := dest.Close(); err == nil {
		err = e
	}
	if err != nil {
		_ = os.Remove(dest.Name())
		return "", err
	}
	return dest.Name(), nil
}

func installRecorder(dir string) (string, error) {
	if strings.ContainsAny(dir, "\n\r\t") {
		return "", errors.New("Invalid recorder location.")
	}
	home := filepath.Join(dir, "login-recorder")
	if err := os.MkdirAll(home, 0700); err != nil {
		return "", err
	}
	if err := ownedDirectory(home, 0077); err != nil {
		return "", err
	}
	stage, err := stageRecorder(home)
	if err != nil {
		return "", err
	}
	defer os.Remove(stage)
	binary := filepath.Join(home, "a-sports-audio")
	if err = os.Rename(stage, binary); err != nil {
		return "", err
	}
	unit := filepath.Join(home, loginName(dir))
	// ':' disables systemd's environment expansion, including dollar signs
	// in user paths. Percent specifiers are independently escaped above.
	text := `[Unit]
Description=A Sports App login recorder
StartLimitIntervalSec=60
StartLimitBurst=5

[Service]
Type=simple
ExecStart=:` + unitArgument(binary) + " --recorder --library " + unitArgument(dir) + `
Restart=on-failure
RestartSec=3s
TimeoutStopSec=20s
UMask=0077
NoNewPrivileges=yes

[Install]
WantedBy=default.target
`
	return unit, replaceIndexFile(unit, []byte(text))
}

func waitLogin(ctx context.Context, dir, desired string) error {
	t := time.NewTicker(150 * time.Millisecond)
	defer t.Stop()
	wait := time.NewTimer(7 * time.Second)
	defer wait.Stop()
	for {
		if reply, err := (remoteStore{dir}).call(serviceRequest{Action: "snapshot"}); err == nil && reply.Snapshot != nil {
			if desired != "" && (reply.ServiceDigest != desired || !reply.Snapshot.Available) {
				return errors.New("The updated recorder could not be verified.")
			}
			return nil
		}
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-wait.C:
			return ErrServiceUnavailable
		case <-t.C:
		}
	}
}

// Register before releasing local ownership. The durable marker is the
// authority on failed starts; retry or disable never makes an unowned guess.
func SetLogin(ctx context.Context, dir string, local *Manager, action string) error {
	if !filepath.IsAbs(dir) || filepath.Clean(dir) != dir || !LoginSupported() {
		return ErrServiceUnsupported
	}
	lock, err := lockFile(dir, "login-recorder.lock")
	if err != nil {
		return errors.New("Cannot lock recorder settings. Wait for another change to finish.")
	}
	defer lock.Close()
	enabled, err := LoginEnabled(dir)
	if err != nil {
		return err
	}
	marker := filepath.Join(dir, loginFlag)
	unit := loginName(dir)
	switch action {
	case "enableLogin":
		if enabled || local == nil || local.config.DataDir != dir {
			return ErrRecorderOwned
		}
		if !local.Snapshot().Available {
			return errors.New("Repair the recording library before enabling login.")
		}
		if local.Snapshot().ActiveCount != 0 {
			return ErrRecorderBusy
		}
		file, err := installRecorder(dir)
		if err != nil {
			return errors.New("Could not install the login recorder. Check storage permissions.")
		}
		if err = userUnit(ctx, "enable", file); err != nil {
			return err
		}
		if err = replaceIndexFile(marker, []byte("1\n")); err != nil {
			_ = userUnit(ctx, "disable", unit)
			return err
		}
		if err = local.CloseIdle(); err != nil {
			if errors.Is(err, ErrRecorderBusy) {
				if removeErr := os.Remove(marker); removeErr != nil {
					return removeErr
				}
				_ = userUnit(ctx, "disable", unit)
			}
			return err
		}
		if err = userUnit(ctx, "start", unit); err != nil {
			return err
		}
		return waitLogin(ctx, dir, "")
	case "updateLogin":
		if !enabled {
			return errors.New("Login recording is off.")
		}
		return updateLogin(ctx, dir)
	case "retryLogin":
		if !enabled {
			return errors.New("Login recording is off.")
		}
		// Refresh a missing helper only with proven exclusive access.
		control, err := lockFile(dir, "recordings.lock")
		if err != nil {
			if _, probe := (remoteStore{dir}).call(serviceRequest{Action: "snapshot"}); probe == nil {
				return nil
			}
			return errors.New("Recorder still owns this library. Wait for reconnection before retrying.")
		}
		file, err := installRecorder(dir)
		_ = control.Close()
		if err != nil {
			return err
		}
		_ = userUnit(ctx, "reset-failed", unit)
		if err = userUnit(ctx, "enable", "--now", file); err != nil {
			return err
		}
		return waitLogin(ctx, dir, "")
	case "disableLogin":
		if !enabled {
			return errors.New("Login recording is already off.")
		}
		if err = StopIdle(dir); errors.Is(err, ErrRecorderBusy) {
			return err
		}
		// A disconnected service may still be recording. Never stop its
		// process without first acquiring the actual scheduler lock.
		control, err := lockFile(dir, "recordings.lock")
		if err != nil {
			return errors.New("Cannot confirm the recorder is idle. Wait for reconnection and retry.")
		}
		defer control.Close()
		// Our unit is linked from the library. disable --now can unlink it
		// before trying to stop it, returning "unit not loaded" and leaving
		// the login marker stranded. Keep the scheduler locked across both.
		if err = userUnit(ctx, "stop", unit); err != nil {
			return err
		}
		if err = userUnit(ctx, "disable", unit); err != nil {
			return err
		}
		return os.Remove(marker)
	}
	return errors.New("Unknown login recorder action.")
}
