package recording

import (
	"testing"
	"time"
)

func TestIdleHandoffPreservesUnprocessedOccurrences(t *testing.T) {
	m, now, count := engineFixture(t)
	saveRule(t, m, rule("elapsed"))
	due := rule("due")
	due.StartTime, due.EndTime = "11:00", "12:00"
	saveRule(t, m, due)
	*now = now.Add(2*time.Hour + time.Minute)
	// No scheduler tick between a long suspend and the owner's handoff.
	if err := m.CloseIdle(); err != nil {
		t.Fatal(err)
	}
	next, err := Open(m.config)
	if err != nil {
		t.Fatal(err)
	}
	defer next.Close()
	next.startCapture = m.startCapture
	next.freeBytes = m.freeBytes
	tick(next)
	tick(next)
	state := next.Snapshot()
	if *count != 1 || state.ActiveCount != 1 || len(state.Recordings) != 2 {
		t.Fatal(state)
	}
	for _, row := range state.Recordings {
		if row.ScheduleID == "elapsed" && row.Status != "missed" {
			t.Fatal(row)
		}
	}
}
