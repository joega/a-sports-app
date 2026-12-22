package recording

import (
	"errors"
	"regexp"
	"strings"
	"time"
)

var teamKey = regexp.MustCompile(`^(nhl|mlb|nfl|nba|college-football|mens-college-basketball|eng\.1|usa\.1):[1-9][0-9]{0,19}$`)

// Validate ownership on disk and during restore too. Restored rules are paused.
func validateTeamSchedule(s Schedule) error {
	id := "team-" + strings.NewReplacer(":", "-", ".", "_").Replace(s.TeamGame)
	if !teamKey.MatchString(s.TeamGame) || s.ID != id || s.Kind != "once" || s.Timezone != "UTC" || len(s.Weekdays) != 0 {
		return errors.New("Invalid team game or recording window.")
	}
	league, _, _ := strings.Cut(s.TeamGame, ":")
	if len(s.TeamIDs) < 1 || len(s.TeamIDs) > 2 || len(s.TeamIDs) == 2 && s.TeamIDs[0] == s.TeamIDs[1] {
		return errors.New("Choose one or two distinct teams for this game.")
	}
	for _, key := range s.TeamIDs {
		if !teamKey.MatchString(key) || !strings.HasPrefix(key, league+":") {
			return errors.New("Invalid team for this game.")
		}
	}
	return nil
}

// The recorder owns the original window once pre-roll begins. Cleanup may
// forget a spent rule only after capture and any recovery have finished.
func (m *Manager) checkTeamWindowLocked(s Schedule, cancel bool) error {
	date, _ := time.Parse("2006-01-02", s.Date)
	o := occurrenceOn(s, date)
	now := m.config.Now()
	spent := cancel && !now.Before(o.captureEnd())
	if !spent && !now.Before(o.captureStart()) {
		return errors.New("The team recording window has already started.")
	}
	for _, r := range m.state.Recordings {
		if r.ScheduleID == s.ID && (!spent || r.Status == "recording" || r.Resume || m.jobs[r.ID] != nil) {
			return errors.New("This game already has a recording.")
		}
	}
	if !spent {
		for key := range m.state.Seen {
			if strings.HasPrefix(key, s.ID+":") {
				return errors.New("This game has already been processed.")
			}
		}
	}
	return nil
}

func (m *Manager) checkTeamDraftLocked(s Schedule) error {
	if err := m.checkTeamWindowLocked(s, false); err != nil {
		return err
	}
	if len(m.state.Recordings) >= maxRecordings || len(m.state.Seen) >= maxOccurrences {
		return errIndexFull
	}
	p, err := m.schedulePreflightLocked(s, m.config.Now())
	if err != nil {
		return err
	}
	switch {
	case p == nil || p.EstimatedBytes <= 0:
		return errors.New("No upcoming team recording.")
	case p.Conflict != nil:
		return errors.New("Another recording overlaps this game and the simultaneous recording limit would be exceeded.")
	case !p.DiskChecked:
		return errors.New("Cannot verify free space in the recording folder.")
	case p.EstimatedBytes > p.LibraryBytes || p.EstimatedBytes > p.DiskBytes:
		return errors.New("Not enough recording space for this game.")
	}
	return nil
}
