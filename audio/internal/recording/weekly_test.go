package recording

import (
	"testing"
	"time"
)

func TestWeeklyRecordingAcrossRestartAndRepeatedHour(t *testing.T) {
	m, now, starts := engineFixture(t)
	*now = parseTime("2026-10-25T05:00:00Z")
	s := rule("sunday")
	s.Kind, s.Timezone = "weekly", "America/New_York"
	s.Weekdays = []int{int(time.Sunday)}
	s.StartTime, s.EndTime = "01:30", "01:45"
	saveRule(t, m, s)

	// The first 01:30 on November 1 is still daylight time. The next
	// Sunday's broadcast must move an hour in UTC to stay at 01:30 local.
	windows := []string{
		"2026-10-25T01:30:00-04:00",
		"2026-11-01T01:30:00-04:00",
		"2026-11-08T01:30:00-05:00",
		"2026-11-15T01:30:00-05:00",
	}
	for i, start := range windows[:3] {
		*now = parseTime(start).Add(-time.Second)
		tick(m)
		before := m.Snapshot()
		if *starts != i || len(before.Recordings) != i || len(before.Schedules) != 1 || before.Schedules[0].NextStart != start {
			t.Fatalf("before %s: starts=%d schedules=%+v history=%+v", start, *starts, before.Schedules, before.Recordings)
		}

		*now = parseTime(start)
		tick(m)
		tick(m)
		active := m.Snapshot()
		if *starts != i+1 || active.ActiveCount != 1 || len(active.Recordings) != i+1 || active.Recordings[0].StartedAt != timestamp(*now) {
			t.Fatalf("at %s: starts=%d history=%+v", start, *starts, active.Recordings)
		}

		*now = now.Add(15 * time.Minute)
		tick(m)
		job := m.jobs[active.Recordings[0].ID]
		if job == nil || !job.stopping {
			t.Fatalf("scheduler did not stop %s at %s", start, *now)
		}
		job.capture.Stop() // Synchronize with the fake's idempotent asynchronous stop.
		tick(m)
		after := m.Snapshot()
		r := after.Recordings[0]
		if after.ActiveCount != 0 || r.Status != "complete" || r.PlannedStart != r.StartedAt || r.PlannedEnd != timestamp(*now) || r.EndedAt != r.PlannedEnd || after.Schedules[0].NextStart != windows[i+1] {
			t.Fatalf("after %s: recording=%+v schedule=%+v", start, r, after.Schedules[0])
		}

		if i == 1 {
			if err := m.Close(); err != nil {
				t.Fatal(err)
			}
			*now = parseTime("2026-11-01T01:30:00-05:00")
			reopened, err := Open(m.config)
			if err != nil {
				t.Fatal(err)
			}
			defer reopened.Close()
			reopened.startCapture, reopened.freeBytes = m.startCapture, m.freeBytes
			m = reopened
			tick(m)
			got := m.Snapshot()
			if *starts != 2 || got.ActiveCount != 0 || len(got.Recordings) != 2 || got.Recordings[0].ID != r.ID || got.Schedules[0].NextStart != windows[i+1] {
				t.Fatalf("repeated hour after restart: starts=%d history=%+v schedules=%+v", *starts, got.Recordings, got.Schedules)
			}
		}
	}
}

func TestStopWeeklyShowsNextOccurrenceImmediately(t *testing.T) {
	m, now, starts := engineFixture(t)
	s := rule("monday")
	s.Kind, s.PreRollSeconds = "weekly", 60
	saveRule(t, m, s)
	*now = now.Add(time.Hour - time.Minute)
	tick(m)
	active := m.Snapshot()
	*now = now.Add(11 * time.Second)
	if err := m.StopRecording(active.Revision, active.Recordings[0].ID); err != nil {
		t.Fatal(err)
	}
	waitFinished(t, m)
	tick(m)
	after := m.Snapshot()
	if *starts != 1 || after.ActiveCount != 0 || after.Recordings[0].Reason != "stopped by user" ||
		!after.Schedules[0].Enabled || after.Schedules[0].NextCaptureStart != "2026-01-12T09:59:00Z" {
		t.Fatalf("stopping one capture changed the weekly schedule: %+v", after)
	}
	*now = parseTime(after.Schedules[0].NextCaptureStart)
	tick(m)
	if *starts != 2 || m.Snapshot().ActiveCount != 1 {
		t.Fatal("next weekly capture did not start")
	}
}
