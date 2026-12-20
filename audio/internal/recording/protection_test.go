package recording

import (
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestRecorderOptionsReloadAndRestart(t *testing.T) {
	m, _, _ := engineFixture(t)
	dir := m.config.DataDir
	t.Setenv("PATH", t.TempDir())
	if s := m.Snapshot(); s.Options != (RecorderOptions{}) || s.Notifications != "off" || s.SleepProtection != "off" {
		t.Fatal("options should default to off")
	}
	opts := RecorderOptions{NotifyOutcomes: true, SleepProtection: true}
	if err := SetOptions(dir, opts); err != nil {
		t.Fatal(err)
	}
	if v, err := LoadOptions(t.TempDir()); err != nil || v != (RecorderOptions{}) {
		t.Fatal("preferences crossed libraries")
	}
	m.mu.Lock()
	m.nextCheck = time.Time{}
	m.reloadOptionsLocked()
	m.mu.Unlock()
	if s := m.Snapshot(); s.Options != opts || s.Notifications != "unavailable" {
		t.Fatalf("preferences did not reload: %+v", s)
	}
	if err := m.Close(); err != nil {
		t.Fatal(err)
	}
	owner, err := Open(m.config)
	if err != nil {
		t.Fatal(err)
	}
	defer owner.Close()
	if owner.Snapshot().Options != opts {
		t.Fatal("options missing after restart")
	}
	if err := os.WriteFile(filepath.Join(dir, optionsFile), []byte(`{"notifyStarts":true,"notifyOutcomes":"invalid"}`), 0600); err != nil {
		t.Fatal(err)
	}
	if v, err := LoadOptions(dir); err == nil || v != (RecorderOptions{}) {
		t.Fatal("accepted malformed options")
	}
	owner.mu.Lock()
	owner.nextCheck = time.Time{}
	owner.reloadOptionsLocked()
	owner.mu.Unlock()
	if owner.Snapshot().Options != (RecorderOptions{}) {
		t.Fatal("malformed options did not disable features")
	}
}
