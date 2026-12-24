package recording

import (
	"errors"
	"strings"
	"testing"
	"time"
)

func TestSkipAiringForecastPreflightAndRestart(t *testing.T) {
	t.Setenv("TZ", "UTC")
	m, _, _ := engineFixture(t)
	settings := m.Snapshot().Settings
	settings.Concurrency = 1
	if err := m.SetSettings(m.Snapshot().Revision, settings); err != nil {
		t.Fatal(err)
	}
	s := rule(strings.Repeat("a", 96))
	s.Kind = "weekly"
	saveRule(t, m, s)
	key := s.ID + ":2026-01-05"
	draft := rule("draft")
	draft.Kind, draft.Date = "once", "2026-01-05"
	check := func(store Store, skipped bool) {
		t.Helper()
		snap := store.Snapshot()
		f := snap.Forecast
		if len(f.Occurrences) != 1 || f.Occurrences[0].Skipped != skipped || f.Occurrences[0].Key != key {
			t.Fatalf("wrong forecast: %+v", f)
		}
		next := "2026-01-05T10:00:00Z"
		if skipped {
			next = "2026-01-12T10:00:00Z"
		}
		p, err := store.SchedulePreflight(draft)
		if err != nil || p == nil || (p.Conflict == nil) != skipped || snap.Schedules[0].NextStart != next {
			t.Fatalf("preview or preflight missed skip: %+v %v %+v", p, err, snap.Schedules)
		}
	}
	check(m, false)
	rev := m.Snapshot().Revision
	if err := m.SetAiringSkipped(rev, s.ID, key, true); err != nil {
		t.Fatal(err)
	}
	check(m, true)
	if err := m.SetAiringSkipped(rev, s.ID, key, false); err == nil {
		t.Fatal("accepted stale restore")
	}
	if err := m.Close(); err != nil {
		t.Fatal(err)
	}
	reopened, err := Open(m.config)
	if err != nil {
		t.Fatal(err)
	}
	defer reopened.Close()
	check(reopened, true)
	if err := reopened.SetAiringSkipped(reopened.Snapshot().Revision, s.ID, key, false); err != nil {
		t.Fatal(err)
	}
	check(reopened, false)
}

func TestSkipAiringGuards(t *testing.T) {
	t.Setenv("TZ", "UTC")
	m, now, _ := engineFixture(t)
	s := rule("weekly")
	s.PreRollSeconds = 60
	saveRule(t, m, s)
	once := rule("once")
	once.Kind, once.Date = "once", "2026-01-05"
	saveRule(t, m, once)
	disabled := rule("off")
	disabled.Enabled = false
	saveRule(t, m, disabled)
	key := "weekly:2026-01-05"
	reject := func(id, k string, skipped bool) {
		t.Helper()
		rev := m.Snapshot().Revision
		if m.SetAiringSkipped(rev, id, k, skipped) == nil || m.Snapshot().Revision != rev {
			t.Fatalf("accepted invalid change %s %q %v", id, k, skipped)
		}
	}
	reject("once", "once:2026-01-05", true)
	reject("off", "off:2026-01-05", true)
	reject(s.ID, "other:2026-01-05", true)
	reject(s.ID, "weekly:2026-01-06", true)
	reject(s.ID, "weekly:2026-01-12", true)
	reject(s.ID, key, false)
	id, _, _ := strings.Cut(skipMarker(key), ":")
	if m.UpsertSchedule(m.Snapshot().Revision, rule(id)) == nil {
		t.Fatal("created a rule over a skip marker")
	}
	*now = now.Add(59 * time.Minute)
	reject(s.ID, key, true)
	*now = now.Add(-time.Second)
	if err := m.SetAiringSkipped(m.Snapshot().Revision, s.ID, key, true); err != nil {
		t.Fatal(err)
	}
	reject(s.ID, key, true)
	*now = now.Add(time.Second)
	reject(s.ID, key, false)
}

func TestSkipAiringPersistenceFailure(t *testing.T) {
	t.Setenv("TZ", "UTC")
	m, _, _ := engineFixture(t)
	saveRule(t, m, rule("weekly"))
	key := "weekly:2026-01-05"
	rev := m.Snapshot().Revision
	persist := m.persist
	defer func() { m.persist = persist }()
	m.persist = func(string, diskState) error { return errIndexFull }
	if err := m.SetAiringSkipped(rev, "weekly", key, true); !errors.Is(err, errIndexFull) {
		t.Fatal(err)
	}
	if m.Snapshot().Revision != rev || m.state.Seen[key] || m.state.Seen[skipMarker(key)] {
		t.Fatal("failed commit left skip markers")
	}
}

func TestSkipAiringSimulatedWeek(t *testing.T) {
	t.Setenv("TZ", "UTC")
	m, now, count := engineFixture(t)
	daily := rule("daily")
	daily.Weekdays = []int{0, 1, 2, 3, 4, 5, 6}
	saveRule(t, m, daily)
	saveRule(t, m, rule("overlap"))
	change := func(key string, skip bool) {
		t.Helper()
		if err := m.SetAiringSkipped(m.Snapshot().Revision, daily.ID, key, skip); err != nil {
			t.Fatal(err)
		}
	}
	change("daily:2026-01-06", true)
	change("daily:2026-01-08", true)
	change("daily:2026-01-08", false)
	*now = now.Add(time.Hour)
	tick(m)
	if *count != 2 {
		t.Fatal("Monday overlap did not start")
	}
	*now = now.Add(-time.Minute)
	for _, skip := range []bool{true, false} {
		if m.SetAiringSkipped(m.Snapshot().Revision, daily.ID, "daily:2026-01-05", skip) == nil {
			t.Fatal("revived consumed occurrence after clock rollback")
		}
	}
	*now = parseTime("2026-01-05T11:00:00Z")
	tick(m)
	tick(m)
	// No polls Tuesday or Wednesday. Only Wednesday should be missed.
	*now = parseTime("2026-01-08T10:00:00Z")
	tick(m)
	for day := 8; day <= 11; day++ {
		*now = time.Date(2026, 1, day, 10, 0, 0, 0, time.UTC)
		tick(m)
		*now = now.Add(time.Hour)
		tick(m)
		tick(m)
	}
	missed := 0
	for _, row := range m.state.Recordings {
		if row.Status == "missed" {
			missed++
			if row.Occurrence != "daily:2026-01-07" {
				t.Fatalf("unexpected missed window: %+v", row)
			}
		}
	}
	if *count != 6 || missed != 1 || len(m.state.Recordings) != 7 {
		t.Fatalf("captures=%d missed=%d rows=%+v", *count, missed, m.state.Recordings)
	}
}
