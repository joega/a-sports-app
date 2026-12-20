package recording

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"time"
)

// RecorderOptions live outside the recording index so the desktop can change
// them even while the background recorder owns the library.
type RecorderOptions struct {
	SleepProtection bool `json:"sleepProtection"`
	NotifyStarts    bool `json:"notifyStarts"`
	NotifyOutcomes  bool `json:"notifyOutcomes"`
}

const optionsFile = "recorder-options.json"

func LoadOptions(dir string) (RecorderOptions, error) {
	var opts RecorderOptions
	if !filepath.IsAbs(dir) || filepath.Clean(dir) != dir {
		return opts, errors.New("invalid recording library directory")
	}
	raw, err := readMetadataFile(filepath.Join(dir, optionsFile), 1024)
	if errors.Is(err, os.ErrNotExist) {
		return opts, nil
	}
	if err != nil {
		return opts, err
	}
	if err := json.Unmarshal(raw, &opts); err != nil {
		return RecorderOptions{}, errors.New("invalid recorder options")
	}
	return opts, nil
}

func SetOptions(dir string, opts RecorderOptions) error {
	if !filepath.IsAbs(dir) || filepath.Clean(dir) != dir {
		return errors.New("invalid recording library directory")
	}
	if err := os.MkdirAll(dir, 0700); err != nil {
		return err
	}
	if err := ownedDirectory(dir, 0022); err != nil {
		return err
	}
	raw, err := json.Marshal(opts)
	if err != nil {
		return err
	}
	return replaceIndexFile(filepath.Join(dir, optionsFile), raw)
}

type protection struct {
	options, diskOptions RecorderOptions
	nextCheck            time.Time
	inhibit              func(context.Context) (sleepLease, error)
	sleepRequest         *sleepRequest
	sleepLease           sleepLease
	sleepFailed          bool
	notices              noticeState
}

func (m *Manager) initProtection() {
	m.inhibit = inhibitSleep
	m.notices.send = sendNotice
	m.reloadOptionsLocked()
}

func (m *Manager) reloadOptionsLocked() {
	now := time.Now()
	if now.Before(m.nextCheck) {
		return
	}
	m.nextCheck = now.Add(time.Second)
	// Missing or invalid preferences fail closed. Limit work to one small
	// metadata read per second, even with a high-frequency scheduler.
	opts, _ := LoadOptions(m.config.DataDir)
	if opts != m.diskOptions {
		m.diskOptions = opts
		m.setOptionsLocked(opts)
	}
}

// SetOptions applies preferences immediately to the local owner. Persist them
// with the package function first if they should survive an owner change.
func (m *Manager) SetOptions(opts RecorderOptions) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.diskOptions = opts
	m.setOptionsLocked(opts)
}

func (m *Manager) setOptionsLocked(opts RecorderOptions) {
	if opts == m.options {
		return
	}
	m.options = opts
	m.resetNoticesLocked()
	m.notify()
}

func (m *Manager) syncProtectionLocked() {
	if m.closed {
		return
	}
	m.syncSleepLocked()
	m.syncNoticesLocked()
}

func (m *Manager) protectionSnapshotLocked(s *Snapshot) {
	s.Options = m.options
	s.SleepProtection = m.sleepStatusLocked()
	s.Notifications = m.notices.status
	if s.Notifications == "" {
		s.Notifications = "off"
	}
}
