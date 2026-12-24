package recording

import (
	"slices"
	"strings"
	"time"
)

// Forecast contains whole padded windows overlapping [From, Through).
// The enclosing snapshot supplies labels and station details by schedule ID.
type Forecast struct {
	DiskBytes   int64                `json:"diskBytes"`
	DiskChecked bool                 `json:"diskChecked"`
	ActiveBytes int64                `json:"activeBytes"`
	From        string               `json:"from"`
	Through     string               `json:"through"`
	Occurrences []ForecastOccurrence `json:"occurrences"`
}

type ForecastOccurrence struct {
	ScheduleID     string `json:"scheduleId"`
	Key            string `json:"key"`
	Start          string `json:"start"`
	End            string `json:"end"`
	CaptureStart   string `json:"captureStart"`
	CaptureEnd     string `json:"captureEnd"`
	EstimatedBytes int64  `json:"estimatedBytes"`
	Skipped        bool   `json:"skipped,omitempty"`
}

func scheduleForecast(rules []Schedule, seen map[string]bool, now time.Time, timezone string) *Forecast {
	loc, err := time.LoadLocation(timezone)
	if err != nil {
		return nil
	}
	// Today and the next six local dates, including short and long DST days.
	y, m, d := now.In(loc).Date()
	through := time.Date(y, m, d+7, 0, 0, 0, 0, loc)
	f := &Forecast{From: timestamp(now), Through: timestamp(through), Occurrences: []ForecastOccurrence{}}
	// At most maxSchedules rules, each recurring at most once per civil day.
	for _, rule := range rules {
		for _, o := range captureOccurrences(rule, now, through) {
			skipped := seen[o.Key] && seen[skipMarker(o.Key)]
			if seen[o.Key] && !skipped {
				continue
			}
			f.Occurrences = append(f.Occurrences, ForecastOccurrence{
				ScheduleID: rule.ID, Key: o.Key,
				Start: timestamp(o.Start), End: timestamp(o.End),
				CaptureStart: timestamp(o.captureStart()), CaptureEnd: timestamp(o.captureEnd()),
				EstimatedBytes: estimatedCaptureBytes(o.captureEnd().Sub(o.captureStart())), Skipped: skipped,
			})
		}
	}
	// All capture boundaries are whole seconds in UTC.
	slices.SortFunc(f.Occurrences, func(a, b ForecastOccurrence) int {
		if a.CaptureStart != b.CaptureStart {
			return strings.Compare(a.CaptureStart, b.CaptureStart)
		}
		return strings.Compare(a.Key, b.Key)
	})
	return f
}
