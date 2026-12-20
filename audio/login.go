package main

import (
	"context"
	"errors"
	"os"
	"os/signal"
	"path/filepath"
	"syscall"
	"time"

	"github.com/joega/a-sports-app/audio/internal/recording"
)

type librarySnapshot struct {
	recording.Snapshot
	LoginSupported bool `json:"loginSupported"`
	LoginEnabled   bool `json:"loginEnabled"`
}

// The login process owns neither a window nor an audio output device.
func runRecorder(dir string) error {
	if !filepath.IsAbs(dir) || filepath.Clean(dir) != dir {
		return errors.New("expected an absolute library")
	}
	enabled, err := recording.LoginEnabled(dir)
	if err != nil {
		return err
	}
	if !enabled {
		return nil
	}
	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer cancel()
	manager, err := recording.Open(recording.Config{DataDir: dir, Backend: &Recorder{}})
	if err != nil {
		return err
	}
	defer manager.Close()
	return recording.Serve(ctx, manager, dir)
}

func (d *dvrSession) connectRecorder() {
	enabled, err := recording.LoginEnabled(d.dir)
	d.managed = enabled
	d.initError = err
	if err != nil {
		return
	}
	if enabled {
		d.store = recording.Remote(d.dir)
	} else if local, err := recording.Open(recording.Config{DataDir: d.dir, Backend: &Recorder{}}); err != nil {
		d.initError = err
	} else {
		d.store = local
	}
}

func (d *dvrSession) login(action string) error {
	if d.exporting != nil || d.saved.Head().ID != "" || d.frozen != nil {
		return errors.New("Stop saved playback and finish clip editing before switching recorders.")
	}
	local, _ := d.store.(*recording.Manager)
	ctx, cancel := context.WithTimeout(context.Background(), 25*time.Second)
	defer cancel()
	err := recording.SetLogin(ctx, d.dir, local, action)
	enabled, check := recording.LoginEnabled(d.dir)
	if check != nil {
		return check
	}
	if d.managed != enabled {
		// A failed marker write can still be visible after rename. Never
		// drop an active capture to reconcile an uncertain preference.
		if local != nil {
			if closeErr := local.CloseIdle(); closeErr != nil {
				return closeErr
			}
		} else if d.store != nil {
			_ = d.store.Close()
		}
		d.store = nil
		d.connectRecorder()
	}
	if err != nil {
		return err
	}
	return d.initError
}
