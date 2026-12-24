package recording

import (
	"errors"
	"testing"
	"time"
)

func TestManualExtensionIsBoundedAndDurable(t *testing.T) {
	m, now, count := engineFixture(t)
	if err := m.StartNow(m.Snapshot().Revision, rule("manual"), time.Hour); err != nil {
		t.Fatal(err)
	}
	s := m.Snapshot()
	row := s.Recordings[0]
	for _, minutes := range []int{-15, 0, 10, 60} {
		if m.ExtendRecording(s.Revision, row.ID, minutes) == nil {
			t.Fatal("accepted minutes", minutes)
		}
	}
	if m.ExtendRecording(s.Revision-1, row.ID, 15) == nil || m.ExtendRecording(s.Revision, "wrong", 15) == nil {
		t.Fatal("accepted stale or wrong target")
	}
	if m.GameStatus(s.Revision, row.ID, GameUpdate{"nhl:123", "live", timestamp(*now)}) == nil {
		t.Fatal("changed an untracked recording")
	}
	for _, minutes := range []int{15, 30, 15, 30, 30} {
		if err := m.ExtendRecording(m.Snapshot().Revision, row.ID, minutes); err != nil {
			t.Fatal(err)
		}
	}
	s = m.Snapshot()
	if m.ExtendRecording(s.Revision, row.ID, 15) == nil {
		t.Fatal("exceeded cap")
	}
	loaded, err := loadState(m.path)
	if err != nil {
		t.Fatal(err)
	}
	got := loaded.Recordings[0]
	if *count != 1 || got.ExtensionMinutes != 120 || got.PlannedEnd != row.PlannedEnd || got.OriginalCaptureEnd != row.CaptureEnd || !got.captureEnd().Equal(now.Add(3*time.Hour)) {
		t.Fatal(got)
	}
	*now = now.Add(65 * time.Minute)
	m.lastNow = *now
	tick(m)
	if m.jobs[row.ID].stopping {
		t.Fatal("stopped at original end")
	}
	if err := m.StopRecording(s.Revision, row.ID); err != nil {
		t.Fatal(err)
	}
	if m.ExtendRecording(m.Snapshot().Revision, row.ID, 15) == nil {
		t.Fatal("revived stopping capture")
	}
}

func TestExtensionProtectsFutureSlotsAndStorage(t *testing.T) {
	m, _, _ := engineFixture(t)
	cfg := m.Snapshot().Settings
	cfg.Concurrency = 1
	if err := m.SetSettings(m.Snapshot().Revision, cfg); err != nil {
		t.Fatal(err)
	}
	next := rule("next")
	next.PreRollSeconds = 60
	saveRule(t, m, next)
	if err := m.StartNow(m.Snapshot().Revision, rule("current"), 45*time.Minute); err != nil {
		t.Fatal(err)
	}
	s := m.Snapshot()
	row := s.Recordings[0]
	if m.ExtendRecording(s.Revision, row.ID, 15) == nil {
		t.Fatal("took the next show's pre-roll")
	}
	if err := m.DeleteSchedule(s.Revision, next.ID); err != nil {
		t.Fatal(err)
	}
	s = m.Snapshot()
	m.freeBytes = func(string) (int64, error) { return 0, errors.New("offline") }
	if m.ExtendRecording(s.Revision, row.ID, 15) == nil {
		t.Fatal("disk unavailable")
	}
	m.freeBytes = func(string) (int64, error) { return cfg.FreeSpaceReserveBytes + 6000, nil }
	if m.ExtendRecording(s.Revision, row.ID, 15) == nil {
		t.Fatal("consumed disk reserve")
	}
	m.freeBytes = func(string) (int64, error) { return 1 << 40, nil }
	cfg.StorageCapBytes = 6000
	if err := m.SetSettings(s.Revision, cfg); err != nil {
		t.Fatal(err)
	}
	if m.ExtendRecording(m.Snapshot().Revision, row.ID, 15) == nil || m.Snapshot().Recordings[0].CaptureEnd != row.CaptureEnd {
		t.Fatal("consumed library reserve or moved deadline")
	}
}

func TestGameExtensionAndConfirmedFinal(t *testing.T) {
	m, now, count := engineFixture(t)
	s := teamRule()
	s.AutoExtend = true
	s.PostRollSeconds = 10 * 60
	if err := m.TeamSchedule(m.Snapshot().Revision, s); err != nil {
		t.Fatal(err)
	}
	*now = now.Add(time.Hour)
	tick(m)
	row := m.Snapshot().Recordings[0]
	if row.GameID != s.TeamGame || !row.AutoExtend {
		t.Fatal(row)
	}
	send := func(state string) error {
		return m.GameStatus(m.Snapshot().Revision, row.ID, GameUpdate{s.TeamGame, state, timestamp(*now)})
	}
	if err := send("live"); err != nil || m.Snapshot().Recordings[0].ExtensionMinutes != 0 {
		t.Fatal("early change", err)
	}
	*now = row.captureEnd().Add(-4 * time.Minute)
	for _, update := range []GameUpdate{
		{"usa.1:999", "live", timestamp(*now)},
		{s.TeamGame, "postponed", timestamp(*now)},
		{s.TeamGame, "final", timestamp(now.Add(-121 * time.Second))},
		{s.TeamGame, "live", timestamp(now.Add(time.Second))},
		{s.TeamGame, "live", ""},
	} {
		if m.GameStatus(m.Snapshot().Revision, row.ID, update) == nil {
			t.Fatal("accepted", update)
		}
	}
	if err := send("delayed"); err != nil {
		t.Fatal(err)
	}
	if send("final") == nil {
		t.Fatal("replayed update")
	}
	*now = now.Add(15 * time.Minute)
	if err := send("live"); err != nil {
		t.Fatal(err)
	}
	if m.Snapshot().Recordings[0].ExtensionMinutes != 30 {
		t.Fatal("missing overtime")
	}
	*now = now.Add(time.Minute)
	if err := send("final"); err != nil {
		t.Fatal(err)
	}
	end := now.Add(10 * time.Minute)
	got := m.Snapshot().Recordings[0]
	if !got.GameFinal || !got.captureEnd().Equal(end) || *count != 1 {
		t.Fatal(got)
	}
	*now = now.Add(time.Minute)
	if send("final") == nil || send("live") == nil {
		t.Fatal("reopened a final")
	}
	if _, err := loadState(m.path); err != nil {
		t.Fatal(err)
	}
	*now = end
	m.lastNow = *now
	tick(m)
	waitFinished(t, m)
	if m.Snapshot().Recordings[0].Status != "complete" {
		t.Fatal(m.Snapshot().Recordings[0])
	}
}

func TestOneTimeGameFinalAndManualFloor(t *testing.T) {
	for _, manual := range []bool{true, false} {
		m, now, _ := engineFixture(t)
		s := rule("game")
		s.AutoExtend = true
		s.GameID = "nhl:123"
		if m.UpsertSchedule(m.Snapshot().Revision, s) == nil {
			t.Fatal("accepted weekly game tracking")
		}
		s.Kind, s.Date, s.Weekdays = "once", "2026-01-05", nil
		saveRule(t, m, s)
		*now = now.Add(time.Hour)
		tick(m)
		row := m.Snapshot().Recordings[0]
		*now = now.Add(10 * time.Minute)
		expected := *now
		if manual {
			if err := m.ExtendRecording(m.Snapshot().Revision, row.ID, 15); err != nil {
				t.Fatal(err)
			}
			expected = row.captureEnd().Add(15 * time.Minute)
		}
		if err := m.GameStatus(m.Snapshot().Revision, row.ID, GameUpdate{s.GameID, "final", timestamp(*now)}); err != nil {
			t.Fatal(err)
		}
		loaded, err := loadState(m.path)
		if err != nil || !loaded.Recordings[0].captureEnd().Equal(expected) {
			t.Fatal(loaded, err)
		}
	}
}

func TestRecordingGameIdentitySurvivesScheduleRemovalAndRestart(t *testing.T) {
	for _, gameID := range []string{"nhl:123", ""} {
		t.Run("game="+gameID, func(t *testing.T) {
			m, now, _ := engineFixture(t)
			// An ordinary booking with the same title, station, time, and rule ID
			// must stay unlinked. Neither booking uses automatic extensions.
			s := rule("game-123")
			s.Kind, s.Date, s.Weekdays = "once", "2026-01-05", nil
			s.Label, s.GameID = "Home vs Away", gameID
			saveRule(t, m, s)
			*now = now.Add(time.Hour)
			tick(m)
			before := m.Snapshot()
			if len(before.Recordings) != 1 || before.Recordings[0].GameID != gameID {
				t.Fatal(before.Recordings)
			}
			if err := m.DeleteSchedule(before.Revision, s.ID); err != nil {
				t.Fatal(err)
			}
			if err := m.Close(); err != nil {
				t.Fatal(err)
			}
			next, err := Open(m.config)
			if err != nil {
				t.Fatal(err)
			}
			defer next.Close()
			next.startCapture, next.freeBytes = m.startCapture, m.freeBytes
			tick(next)
			after := next.Snapshot()
			if len(after.Schedules) != 0 || len(after.Recordings) != 2 || after.ActiveCount != 1 {
				t.Fatal(after.Recordings)
			}
			for _, row := range after.Recordings {
				if row.GameID != gameID || row.AutoExtend || row.Label != s.Label ||
					(row.ID != before.Recordings[0].ID && row.ParentID != before.Recordings[0].ID) {
					t.Fatal(row)
				}
			}
		})
	}
}
