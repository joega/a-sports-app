package recording

import (
	"errors"
	"os"
	"path/filepath"
	"time"
)

// UpgradeSafe runs after the desktop relinquishes its library and again just
// before starting the replacement. Never open a second recorder to inspect it.
func UpgradeSafe(dir string, now time.Time) bool {
	if !filepath.IsAbs(dir) || filepath.Clean(dir) != dir {
		return false
	}
	enabled, err := LoginEnabled(dir)
	if err != nil {
		return false
	}
	if enabled {
		snap := Remote(dir).Snapshot()
		return snap.Available && snap.Error == "" && snap.ActiveCount == 0 && clearWindow(snap.Schedules, now)
	}
	if ownedDirectory(dir, 0022) != nil {
		return false
	}
	lock, err := lockFile(dir, "recordings.lock")
	if err != nil {
		return false
	}
	defer lock.Close()
	if _, err = os.Lstat(filepath.Join(dir, "library-restore.json")); !errors.Is(err, os.ErrNotExist) {
		return false
	}
	state, err := loadState(filepath.Join(dir, "recordings.json"))
	if errors.Is(err, os.ErrNotExist) {
		return true
	}
	for _, r := range state.Recordings {
		if r.Status == "recording" || r.Deleting {
			return false
		}
	}
	return err == nil && clearWindow(state.Schedules, now)
}

func clearWindow(rules []Schedule, now time.Time) bool {
	for _, rule := range rules {
		if !rule.Enabled {
			continue
		}
		if _, err := time.LoadLocation(rule.Timezone); err != nil || rule.Timezone == "" {
			return false
		}
		// Use the recorder's own DST, overnight and padding rules.
		if len(captureOccurrences(rule, now, now.Add(10*time.Minute+time.Second))) != 0 {
			return false
		}
	}
	return true
}
