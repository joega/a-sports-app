package main

import (
	"context"
	"testing"
	"time"
)

func TestCaptureMovesDeadlineAndSampleBudget(t *testing.T) {
	ctx, cancel := context.WithCancel(t.Context())
	defer cancel()
	start := time.Now()
	window := captureWindow{limit: Rate, write: func([]int16) error { return nil }}
	job := capture{ctx: ctx, end: start.Add(time.Second), window: &window, timer: time.AfterFunc(time.Second, cancel)}
	defer job.timer.Stop()
	if !job.SetEnd(start.Add(16*time.Second)) || window.limit != 16*Rate {
		t.Fatal("sample budget did not grow", window.limit)
	}
	if err := window.emit(make([]int16, 4*Rate)); err != nil || window.limit != 14*Rate {
		t.Fatal("audio stopped at original end", window.limit, err)
	}
	if !job.SetEnd(time.Now()) {
		t.Fatal("could not move deadline earlier")
	}
	select {
	case <-ctx.Done():
	case <-time.After(time.Second):
		t.Fatal("did not stop at revised end")
	}
	if job.SetEnd(time.Now().Add(time.Hour)) {
		t.Fatal("revived stopped encoder")
	}
}
