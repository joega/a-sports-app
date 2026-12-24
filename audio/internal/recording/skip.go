package recording

import (
	"crypto/sha256"
	"errors"
	"fmt"
	"regexp"
	"strings"
)

var skipMarkerID = regexp.MustCompile(`^skip-[0-9a-f]{64}$`)

// The ordinary occurrence key blocks capture even on older recorders.
// A second ledger key distinguishes a reversible skip from a consumed
// occurrence, including after a restart. Both expire on the same civil date.
// Keep the ID within the existing limit even for imported 96-byte rule IDs.
func skipMarker(key string) string {
	id, day, _ := strings.Cut(key, ":")
	return fmt.Sprintf("skip-%x:%s", sha256.Sum256([]byte(id)), day)
}

// SetAiringSkipped changes only the ledger. Recompute the window under the
// scheduler lock because the clock may have crossed pre-roll since preview.
func (m *Manager) SetAiringSkipped(revision int64, id, key string, skipped bool) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if err := m.writable(revision); err != nil {
		return err
	}
	now := m.config.Now()
	var target Schedule
	for _, rule := range m.state.Schedules {
		if rule.ID == id && rule.Enabled && rule.Kind != "once" {
			target = rule
			break
		}
	}
	if target.ID == "" || skipMarkerID.MatchString(id) {
		return errors.New("Choose an enabled weekly schedule.")
	}
	f := scheduleForecast([]Schedule{target}, m.state.Seen, now, machineTimezone())
	if f != nil {
		for _, o := range f.Occurrences {
			if o.Key == key && o.Skipped != skipped && parseTime(o.CaptureStart).After(now) {
				return m.changeSkipLocked(key, skipped)
			}
		}
	}
	return errors.New("This airing is no longer available to change. Refresh the schedule.")
}

func (m *Manager) changeSkipLocked(key string, skipped bool) error {
	marker := skipMarker(key)
	markerID, _, _ := strings.Cut(marker, ":")
	// A legacy import may already have used the marker as a schedule ID.
	// Never erase a real capture's ledger entry, even after a clock rollback.
	for _, rule := range m.state.Schedules {
		if rule.ID == markerID {
			return errors.New("This airing conflicts with another schedule ID.")
		}
	}
	for _, row := range m.state.Recordings {
		if row.Occurrence == key || row.Occurrence == marker {
			return errors.New("This airing already has a recording history.")
		}
	}
	s := m.state.clone()
	if skipped {
		if s.Seen[marker] || s.Seen[key] {
			return errors.New("This airing is already in the recording history.")
		}
		if len(s.Seen)+2 > maxOccurrences {
			return boundsError("occurrence ledger", maxOccurrences)
		}
		s.Seen[key], s.Seen[marker] = true, true
	} else {
		delete(s.Seen, key)
		delete(s.Seen, marker)
	}
	return m.commit(s)
}
