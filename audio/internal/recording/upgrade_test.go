package recording

import (
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestUpgradeWindow(t *testing.T) {
	now := time.Date(2030, 1, 5, 23, 50, 0, 0, time.UTC)
	r := rule("handoff")
	r.Kind, r.Date, r.Timezone = "once", "2030-01-06", "UTC"
	r.StartTime, r.EndTime = "00:05", "01:00"
	r.PreRollSeconds = 300
	if clearWindow([]Schedule{r}, now) || clearWindow([]Schedule{r}, now.Add(time.Hour)) {
		t.Fatal("restart during capture window")
	}
	if !clearWindow([]Schedule{r}, now.Add(-time.Minute)) {
		t.Fatal("safe interval blocked")
	}
	r.Timezone = "Unknown/Nowhere"
	if clearWindow([]Schedule{r}, now) {
		t.Fatal("unverified schedule")
	}
	r.Enabled = false
	if !clearWindow([]Schedule{r}, now) {
		t.Fatal("disabled schedule")
	}
}

func TestUpgradeDoesNotTakeOwnership(t *testing.T) {
	if !LocalStorageSupported() {
		t.Skip("no local storage")
	}
	dir := filepath.Join(t.TempDir(), "private")
	if err := preparePrivateDirectory(dir); err != nil {
		t.Fatal(err)
	}
	if !UpgradeSafe(dir, time.Now()) {
		t.Fatal("empty store")
	}
	lock, err := lockFile(dir, "recordings.lock")
	if err != nil {
		t.Fatal(err)
	}
	if UpgradeSafe(dir, time.Now()) {
		t.Error("other owner")
	}
	lock.Close()
	if err = os.WriteFile(filepath.Join(dir, "recordings.json"), []byte("{"), 0600); err != nil {
		t.Fatal(err)
	}
	if UpgradeSafe(dir, time.Now()) {
		t.Fatal("damaged library")
	}
}
