package recording

import (
	"encoding/json"
	"fmt"
	"strings"
	"testing"
	"time"
)

func TestForecastCalendarBoundsAndLedger(t *testing.T) {
	now := parseTime("2026-03-07T00:10:00-05:00")
	overnight := rule("overnight")
	overnight.Weekdays = []int{5}
	overnight.StartTime, overnight.EndTime = "23:00", "00:05"
	overnight.Timezone = "America/New_York"
	overnight.PostRollSeconds = 600
	last := rule("last")
	last.Kind, last.Date = "once", "2026-03-14"
	last.StartTime, last.EndTime = "04:00", "04:30"
	last.PreRollSeconds = 60
	outside := last
	outside.ID, outside.PreRollSeconds = "outside", 0
	gap := rule("gap")
	gap.Timezone, gap.StartTime, gap.EndTime = overnight.Timezone, "02:20", "03:20"
	gap.Weekdays = []int{0}
	disabled := rule("disabled")
	disabled.Enabled = false
	skipped := "skip:2026-03-09"
	seen := map[string]bool{"seen:2026-03-09": true, skipped: true, skipMarker(skipped): true}
	rules := []Schedule{last, outside, rule("seen"), rule("skip"), disabled, overnight, gap}
	f := scheduleForecast(rules, seen, now, overnight.Timezone)
	if f.From != "2026-03-07T05:10:00Z" || f.Through != "2026-03-14T04:00:00Z" || len(f.Occurrences) != 4 {
		t.Fatalf("wrong local dates or eligibility: %+v", f)
	}
	first := f.Occurrences[0]
	if first.Key != "overnight:2026-03-06" || first.Start != "2026-03-07T04:00:00Z" ||
		first.End != "2026-03-07T05:05:00Z" || first.CaptureEnd != "2026-03-07T05:15:00Z" || first.EstimatedBytes != 13_500_000 {
		t.Fatalf("lost previous day's padded show: %+v", first)
	}
	if !f.Occurrences[1].Skipped || f.Occurrences[1].Key != skipped ||
		f.Occurrences[2].Key != "overnight:2026-03-13" || f.Occurrences[3].CaptureStart != "2026-03-14T03:59:00Z" {
		t.Fatalf("incorrect order, skip or pre-roll: %+v", f)
	}
}

func TestForecastFoldUsesElapsedTime(t *testing.T) {
	s := rule("fold")
	s.Timezone, s.StartTime, s.EndTime = "America/New_York", "01:30", "02:30"
	s.Weekdays = []int{0}
	f := scheduleForecast([]Schedule{s}, nil, parseTime("2026-11-01T00:00:00-04:00"), s.Timezone)
	if len(f.Occurrences) != 1 || f.Occurrences[0].Start != "2026-11-01T05:30:00Z" ||
		f.Occurrences[0].EstimatedBytes != 21_600_000 || f.Through != "2026-11-08T05:00:00Z" {
		t.Fatalf("expected one two-hour capture: %+v", f)
	}
}

func TestForecastSnapshotStorageAndIsolation(t *testing.T) {
	t.Setenv("TZ", "UTC")
	m, now, count := engineFixture(t)
	saveRule(t, m, rule("weekly"))
	reserve := m.Snapshot().Settings.FreeSpaceReserveBytes
	probes := 0
	m.freeBytes = func(string) (int64, error) { probes++; return reserve + 12345, nil }
	if err := m.StartNow(m.Snapshot().Revision, rule(""), 5*time.Minute); err != nil {
		t.Fatal(err)
	}
	*now = now.Add(time.Minute)
	probes = 0 // Exclude the capture startup check.
	s := m.Snapshot()
	f := s.Forecast
	if !f.DiskChecked || f.DiskBytes != 12345 || f.ActiveBytes != 720000 || len(f.Occurrences) != 1 {
		t.Fatalf("unexpected forecast: %+v", f)
	}
	f.Occurrences[0].Key = "edited"
	next := m.Snapshot()
	if probes != 1 || next.Forecast.Occurrences[0].Key != "weekly:2026-01-05" || next.Revision != s.Revision || *count != 1 {
		t.Fatalf("snapshot changed recorder state or repeated disk probe: %+v, probes=%d", next.Forecast, probes)
	}
}

func TestForecastProtocolBound(t *testing.T) {
	rules := make([]Schedule, maxSchedules)
	for i := range rules {
		s := rule(fmt.Sprintf("%096d", i))
		s.Weekdays = []int{0, 1, 2, 3, 4, 5, 6}
		s.StartTime, s.EndTime = "23:45", "00:15"
		rules[i] = s
	}
	f := scheduleForecast(rules, nil, parseTime("2026-01-05T00:00:00Z"), "UTC")
	data, err := json.Marshal(f)
	if err != nil || len(f.Occurrences) != 8*maxSchedules || len(data) > 512<<10 || strings.Contains(string(data), "example.test") {
		t.Fatalf("forecast size=%d rows=%d err=%v", len(data), len(f.Occurrences), err)
	}
}
