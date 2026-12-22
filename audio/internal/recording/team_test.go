package recording

import (
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"
)

func teamRule() Schedule {
	s := rule("team-usa_1-123")
	s.Kind, s.Date, s.Weekdays = "once", "2026-01-05", nil
	s.TeamGame, s.TeamIDs = "usa.1:123", []string{"usa.1:12", "usa.1:13"}
	return s
}

func TestTeamOwnership(t *testing.T) {
	m, _, _ := engineFixture(t)
	s := teamRule()
	before := m.Snapshot().Revision
	saveRule(t, m, rule(s.ID))
	rev := m.Snapshot().Revision
	for _, r := range []int64{before, rev} {
		if m.TeamSchedule(r, s) == nil || m.TeamCancel(r, s.ID) == nil {
			t.Fatal("modified manual rule")
		}
	}
	if err := m.DeleteSchedule(rev, s.ID); err != nil {
		t.Fatal(err)
	}
	rev = m.Snapshot().Revision
	for _, change := range []func(*Schedule){
		func(s *Schedule) { s.ID = "other" },
		func(s *Schedule) { s.TeamIDs = nil },
		func(s *Schedule) { s.TeamIDs = []string{"usa.1:2", "usa.1:2"} },
		func(s *Schedule) { s.TeamIDs = []string{"nhl:2"} },
		func(s *Schedule) { s.TeamGame = "usa.1:0123"; s.ID = "team-usa_1-0123" },
		func(s *Schedule) { s.Kind = "weekly"; s.Weekdays = []int{1} },
		func(s *Schedule) { s.Timezone = "America/New_York" },
		func(s *Schedule) { s.Enabled = false },
		func(s *Schedule) { s.PreRollSeconds = 3600 },
	} {
		bad := s
		change(&bad)
		if m.TeamSchedule(rev, bad) == nil {
			t.Fatal("accepted invalid game", bad)
		}
	}
	if err := m.TeamSchedule(rev, s); err != nil {
		t.Fatal(err)
	}
	s.TeamIDs[0] = "usa.1:99"
	snap := m.Snapshot()
	if snap.Schedules[0].TeamIDs[0] != "usa.1:12" {
		t.Fatal("mutable ownership")
	}
	snap.Schedules[0].TeamIDs[0] = "usa.1:999"
	if m.Snapshot().Schedules[0].TeamIDs[0] != "usa.1:12" {
		t.Fatal("mutable snapshot")
	}
	if m.UpsertSchedule(snap.Revision, rule(s.ID)) == nil || m.DeleteSchedule(snap.Revision, s.ID) == nil || m.TeamCancel(rev, s.ID) == nil {
		t.Fatal("unguarded edit")
	}
	s.Date = "2026-01-06"
	if err := m.TeamSchedule(snap.Revision, s); err != nil {
		t.Fatal(err)
	}
	loaded, err := loadState(m.path)
	if err != nil || len(loaded.Schedules) != 1 || loaded.Schedules[0].Date != s.Date || loaded.Schedules[0].TeamIDs[0] != s.TeamIDs[0] {
		t.Fatal("reschedule failed", err)
	}
}

func TestTeamPreflight(t *testing.T) {
	m, _, _ := engineFixture(t)
	settings := m.Snapshot().Settings
	settings.Concurrency = 1
	if err := m.SetSettings(m.Snapshot().Revision, settings); err != nil {
		t.Fatal(err)
	}
	saveRule(t, m, rule("weekly"))
	s := teamRule()
	s.StartTime, s.EndTime, s.PreRollSeconds = "11:00", "12:00", 60
	rev := m.Snapshot().Revision
	if err := m.TeamSchedule(rev, s); err == nil || !strings.Contains(err.Error(), "overlap") {
		t.Fatal(err)
	}
	s.PreRollSeconds = 0
	m.freeBytes = func(string) (int64, error) { return settings.FreeSpaceReserveBytes + 1, nil }
	if err := m.TeamSchedule(rev, s); err == nil || !strings.Contains(err.Error(), "space") {
		t.Fatal(err)
	}
	m.freeBytes = func(string) (int64, error) { return 1 << 40, nil }
	if err := m.TeamSchedule(rev, s); err != nil {
		t.Fatal(err)
	}
	s.ID, s.TeamGame = "team-usa_1-124", "usa.1:124"
	if err := m.TeamSchedule(m.Snapshot().Revision, s); err == nil || !strings.Contains(err.Error(), "overlap") {
		t.Fatal(err)
	}
}

func TestTeamSpentCleanup(t *testing.T) {
	m, now, count := engineFixture(t)
	s := teamRule()
	if err := m.TeamSchedule(m.Snapshot().Revision, s); err != nil {
		t.Fatal(err)
	}
	*now = now.Add(time.Hour)
	tick(m)
	snap := m.Snapshot()
	s.Date = "2026-01-06"
	if *count != 1 || m.TeamSchedule(snap.Revision, s) == nil || m.TeamCancel(snap.Revision, s.ID) == nil {
		t.Fatal("unguarded capture")
	}
	*now = now.Add(time.Hour)
	if m.TeamCancel(snap.Revision, s.ID) == nil {
		t.Fatal("removed running rule")
	}
	if err := m.StopRecording(snap.Revision, snap.Recordings[0].ID); err != nil {
		t.Fatal(err)
	}
	for deadline := time.Now().Add(time.Second); m.Snapshot().ActiveCount > 0 && time.Now().Before(deadline); {
		tick(m)
		time.Sleep(time.Millisecond)
	}
	if err := m.TeamCancel(m.Snapshot().Revision, s.ID); err != nil {
		t.Fatal(err)
	}
	after := m.Snapshot()
	if len(after.Schedules) != 0 || len(after.Recordings) != 1 || !after.Recordings[0].Playable || m.TeamSchedule(after.Revision, s) == nil {
		t.Fatal("lost or duplicated recorded game", after)
	}
}

func TestTeamRestoreRemainsPaused(t *testing.T) {
	m, _, _ := engineFixture(t)
	s := teamRule()
	if err := m.TeamSchedule(m.Snapshot().Revision, s); err != nil {
		t.Fatal(err)
	}
	export := filepath.Join(t.TempDir(), "export.json")
	if err := m.MetadataExport(export); err != nil {
		t.Fatal(err)
	}
	if err := m.TeamCancel(m.Snapshot().Revision, s.ID); err != nil {
		t.Fatal(err)
	}
	if err := m.MetadataPreview(export, ""); err != nil {
		t.Fatal(err)
	}
	if err := m.MetadataRestore(m.Snapshot().Metadata.Preview.Token); err != nil {
		t.Fatal(err)
	}
	snap := m.Snapshot()
	if len(snap.Schedules) != 1 || snap.Schedules[0].Enabled || snap.Schedules[0].TeamGame != s.TeamGame || !slices.Equal(snap.Schedules[0].TeamIDs, s.TeamIDs) {
		t.Fatal("restored team ownership or enabled state changed")
	}
	if m.TeamSchedule(snap.Revision, s) == nil {
		t.Fatal("automatic update re-enabled restored game")
	}
	if err := m.TeamCancel(snap.Revision, s.ID); err != nil {
		t.Fatal(err)
	}
}
