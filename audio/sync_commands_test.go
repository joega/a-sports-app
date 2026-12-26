package main

import (
	"errors"
	"net/http"
	"slices"
	"testing"
)

func TestSyncCommandsTuneSeekAndLive(t *testing.T) {
	// Leave the receiver blocked in memory and supply the audio ourselves.
	tr := &blockedRadioTransport{started: make(chan string, 1), stopped: make(chan string, 1)}
	old := client
	client = &http.Client{Transport: tr}
	defer func() { client = old }()
	t.Setenv("XDG_CACHE_HOME", t.TempDir())
	r := radio{output: &player{}, rewind: 5}
	defer r.close()
	id := "speaker"
	r.output.routes.devices = []outputDevice{{id, "Speaker"}}
	apply := func(c request) reply {
		t.Helper()
		if err := r.apply(c); err != nil {
			t.Fatal(c.Op, err)
		}
		return r.snapshot(1, nil)
	}
	apply(request{Op: "output", OutputID: &id, DelayMs: 1500})
	apply(request{Op: "tune", Station: "custom-test", StreamURL: "https://radio.invalid/stream", Generation: 1})
	feed(t, r.history, 4)
	r.manager = &outputManager{}
	defer func() { r.manager = nil }()
	r.manager.ready.Store(true)
	if s := r.snapshot(1, nil); !s.Syncing || s.Playing || s.Position != 0 {
		t.Fatal("tune ignored the selected output delay", s.LiveFields, s.Position)
	}
	r.history.Render(make([]byte, 4*Rate))
	if s := r.snapshot(1, nil); !s.Syncing || s.Position != 0 {
		t.Fatal("tune skipped the initial hold")
	}
	apply(request{Op: "pause"})
	end := 4000
	if s := apply(request{Op: "seek", Position: &end}); s.State != "paused" || s.Syncing || s.Position != 2500 {
		t.Fatal("paused seek exceeded delayed edge", s.LiveFields, s.Position)
	}
	if s := apply(request{Op: "live"}); !s.Playing || s.Syncing || s.Duration-s.Position != 1625 {
		t.Fatal("Go Live lost the delay or jitter buffer", s.LiveFields, s.Position)
	}
	if s := apply(request{Op: "syncDelay", OutputID: &id, DelayMs: 2000}); !s.Syncing || s.Playing {
		t.Fatal("delay increase did not hold playback", s.LiveFields)
	}
	if err := r.history.Append(make([]int16, Rate)); err != nil {
		t.Fatal(err)
	}
	r.history.Render(make([]byte, 4*Rate/2))
	if s := r.snapshot(1, nil); !s.Playing || s.Syncing || s.Duration-s.Position != 2125 {
		t.Fatal("changing delay consumed history", s.LiveFields, s.Position)
	}
}

func TestSyncCommandsValidateAndSwitch(t *testing.T) {
	r := radio{output: &player{}, manager: &outputManager{reset: make(chan struct{}, 1)}}
	o := r.routeState()
	system, speaker := "", "speaker"
	o.devices = []outputDevice{{speaker, "Speaker"}}
	apply := func(op string, id *string, ms int) {
		t.Helper()
		if err := r.apply(request{Op: op, OutputID: id, DelayMs: ms}); err != nil {
			t.Fatal(op, err)
		}
	}
	apply("syncDelay", &system, 700)
	for _, op := range []string{"syncDelay", "output"} {
		for _, ms := range []int{-100, 99, maxSyncDelayMs + 100} {
			if err := r.apply(request{Op: op, OutputID: &system, DelayMs: ms}); err == nil {
				t.Fatal("accepted invalid delay", op, ms)
			}
		}
	}
	apply("syncDelay", nil, 0)
	apply("syncDelay", &speaker, 1000)
	if o.delayMs.Load() != 700 {
		t.Fatal("stale or invalid request changed the playing route")
	}

	for _, fail := range []bool{true, false} {
		apply("output", &speaker, maxSyncDelayMs)
		select {
		case <-r.manager.reset:
		default:
			t.Fatal("pending route did not request an output refresh")
		}
		apply("syncDelay", &system, 500)
		if !o.switching || o.delayMs.Load() != 700 {
			t.Fatal("delay changed before the handoff")
		}
		var attempts []string
		if err := o.open(func(id string) error {
			attempts = append(attempts, id)
			if (id == speaker && o.delayMs.Load() != maxSyncDelayMs) || (id == system && o.delayMs.Load() != 700) {
				t.Fatal("first render would use the wrong delay", id, o.delayMs.Load())
			}
			if fail && id == speaker {
				return errors.New("speaker unavailable")
			}
			return nil
		}); err != nil {
			t.Fatal(err)
		}
		s := o.take()
		if fail {
			if !slices.Equal(attempts, []string{speaker, system}) || s.Selected != system || s.Error == "" || o.delayMs.Load() != 700 {
				t.Fatal("failed switch lost the previous delay", attempts, s, o.delayMs.Load())
			}
		} else if !slices.Equal(attempts, []string{speaker}) || s.Selected != speaker || s.Error != "" || o.delayMs.Load() != maxSyncDelayMs {
			t.Fatal("successful switch did not commit delay", attempts, s, o.delayMs.Load())
		}
	}
	apply("syncDelay", &system, 0)
	if o.delayMs.Load() != maxSyncDelayMs {
		t.Fatal("old route reset the new delay")
	}
	apply("syncDelay", &speaker, 0)
	if o.delayMs.Load() != 0 {
		t.Fatal("could not reset delay")
	}
}

// A forward skip or drag to the live edge must leave a small amount of
// playable audio for the next callback, even before another packet arrives.
func TestPlayingSeekKeepsLiveHeadroom(t *testing.T) {
	for _, delay := range []int{0, 1500} {
		h := newTestPlayer(t, 5)
		h.setSyncDelay(delay)
		feed(t, h, 4)
		r := radio{history: h, rewind: 5}
		end := 4000
		seek := func() {
			t.Helper()
			if err := r.apply(request{Op: "seek", Position: &end}); err != nil {
				t.Fatal(err)
			}
		}
		seek()
		h.Render(make([]byte, 4*block))
		if h.played != block || h.rebuffering || h.cursor != h.end-h.syncDelay-Rate/8+block {
			t.Fatalf("delay=%d, cursor=%d, rendered=%d, buffering=%t", delay, h.cursor, h.played, h.rebuffering)
		}
		// A second forward skip inside the reserve must never replay audio.
		at := h.cursor
		seek()
		if h.cursor != at {
			t.Fatal("forward skip moved back or discarded the reserve")
		}
		h.paused = true
		seek()
		if !h.paused || h.cursor != h.end-h.syncDelay {
			t.Fatal("paused seek lost its exact position")
		}
	}
}
