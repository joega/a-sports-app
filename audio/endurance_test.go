package main

import (
	"net/http"
	"net/http/httptest"
	"os"
	"sync/atomic"
	"testing"
	"time"
)

// Like Yakker's tools/desktop/endurance.py, track actual rendered frames.
// Live only intentionally has no public timeline until the first pause.
func TestRadioEndurance(t *testing.T) {
	value := os.Getenv("A_SPORTS_APP_RADIO_SOAK")
	if value == "" {
		t.Skip("set A_SPORTS_APP_RADIO_SOAK to a duration from 1m to 12h")
	}
	duration, err := time.ParseDuration(value)
	if err != nil || duration < time.Minute || duration > 12*time.Hour {
		t.Fatal("invalid soak duration")
	}
	tone, err := os.ReadFile("testdata/tone.aac")
	if err != nil {
		t.Fatal(err)
	}
	// One fixture is 27 ADTS frames of 1024 samples at 44.1 kHz. Send
	// small chunks against one clock, without accumulating sleep drift.
	var requests, active atomic.Int32
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		active.Add(1)
		defer active.Add(-1)
		n := requests.Add(1)
		w.Header().Set("Content-Type", "audio/aac")
		start := time.Now()
		for i := int64(0); ; i++ {
			part := int(i % 9)
			if _, err := w.Write(tone[part*len(tone)/9 : (part+1)*len(tone)/9]); err != nil {
				return
			}
			w.(http.Flusher).Flush()
			due := time.Duration((i+1)*3072) * time.Second / 44100
			select {
			case <-req.Context().Done():
				return
			case <-time.After(time.Until(start.Add(due))):
			}
			// First loss during playback, second while paused.
			if n == 1 && due >= 12*time.Second || n == 2 && due >= 14*time.Second {
				return
			}
		}
	}))
	defer srv.Close()
	t.Setenv("A_SPORTS_APP_WBZ_URL", srv.URL)
	r, err := newRadio(true)
	if err != nil {
		t.Fatal(err)
	}
	defer r.close()
	apply := func(c request) {
		t.Helper()
		if err := r.apply(c); err != nil {
			t.Fatal(err)
		}
	}
	zero := 0
	apply(request{Op: "rewind", Rewind: &zero})
	apply(request{Op: "tune", Station: "wbz-fm", Generation: 1})
	h := r.history
	start := time.Now()
	var lastInput, lastOutput, lastLog time.Duration
	var prevEnd, prevPlayed, held int64
	var paused, resumed, live bool
	gate := progressGate{interval: 10, deferPeaks: true}
	ticker := time.NewTicker(100 * time.Millisecond)
	defer ticker.Stop()
	for range ticker.C {
		elapsed := time.Since(start)
		if _, err := r.tick(); err != nil || r.history != h {
			t.Fatalf("session changed at %s: %v", elapsed, err)
		}
		r.nextReply(0, nil, nil, &gate)
		end, cursor, played := h.Stats()
		if end > prevEnd {
			lastInput = elapsed
		}
		if played > prevPlayed {
			lastOutput = elapsed
		}
		if end < prevEnd || played < prevPlayed || cursor > end || played > cursor ||
			elapsed-lastInput > 5*time.Second || (!paused || resumed) && elapsed-lastOutput > 5*time.Second {
			t.Fatalf("invalid or stalled audio at %s: %d/%d/%d", elapsed, end, cursor, played)
		}
		prevEnd, prevPlayed = end, played
		if elapsed >= 23*time.Second && !paused {
			apply(request{Op: "pause"})
			_, held, _ = h.Stats()
			paused = true
		} else if paused && !resumed {
			if cursor != held {
				t.Fatal("pause moved during recovery")
			}
			if elapsed >= 33*time.Second {
				if requests.Load() != 3 || end-held < 6*Rate {
					t.Fatal("missed paused reconnect or temporary rewind")
				}
				apply(request{Op: "play"})
				lastOutput = elapsed
				resumed = true
			}
		} else if elapsed >= 38*time.Second && !live {
			if cursor-held < 4*Rate {
				t.Fatal("temporary rewind did not render")
			}
			apply(request{Op: "live"})
			live = true
		}
		if elapsed-lastLog >= time.Minute || elapsed >= duration {
			t.Logf("elapsed=%s received=%.3fs rendered=%.3fs delay=%.3fs connections=%d", elapsed.Round(time.Millisecond), float64(end)/Rate, float64(played)/Rate, float64(end-cursor)/Rate, requests.Load())
			lastLog = elapsed
		}
		if elapsed >= duration {
			if requests.Load() != 3 || active.Load() != 1 || end-cursor > 2*Rate ||
				float64(played)/Rate < elapsed.Seconds()-16 {
				t.Fatal("unexpected connection, backlog or lost playback time")
			}
			break
		}
	}
	h.mu.Lock()
	light := h.liveOnly && h.deferred && h.disk == nil
	h.mu.Unlock()
	if !light {
		t.Fatal("history still active after Go live")
	}
	apply(request{Op: "stop"})
	for deadline := time.Now().Add(time.Second); active.Load() != 0 && time.Now().Before(deadline); {
		time.Sleep(10 * time.Millisecond)
	}
	if active.Load() != 0 || r.history != nil || r.manager != nil {
		t.Fatal("stream or device left active after Stop")
	}
}
