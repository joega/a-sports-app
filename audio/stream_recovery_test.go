package main

import (
	"context"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"sync/atomic"
	"testing"
	"time"
)

func TestStreamRecoveryTruncatedHLSSegment(t *testing.T) {
	tone, err := os.ReadFile("testdata/tone.aac")
	if err != nil {
		t.Fatal(err)
	}
	var playlists, first, second atomic.Int32
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		switch req.URL.Path {
		case "/radio":
			if playlists.Add(1) > 2 {
				<-req.Context().Done()
				return
			}
			fmt.Fprint(w, "#EXTM3U\n#EXT-X-TARGETDURATION:1\n#EXT-X-MEDIA-SEQUENCE:18\n"+
				"#EXTINF:0.6,\nfirst\n#EXTINF:0.6,\nsecond\n")
		case "/first":
			first.Add(1)
			w.Write(tone)
		case "/second":
			if second.Add(1) == 1 {
				// Drop halfway through the response, then serve the full segment on retry.
				w.Header().Set("Content-Length", fmt.Sprint(len(tone)))
				w.Write(tone[:len(tone)/2])
				return
			}
			w.Write(tone)
		default:
			t.Errorf("unexpected request: %s", req.URL.Path)
			http.NotFound(w, req)
		}
	}))
	defer srv.Close()
	r := recoveryRadio(t, srv.URL+"/radio", time.Millisecond)
	defer r.close()
	s := awaitSnapshot(t, r, func(s reply) bool { return s.Duration >= 1100 })
	if s.Duration > 1300 || s.RetryLimit != 0 || s.State != "paused" || s.Position != 0 ||
		first.Load() != 1 || second.Load() != 2 {
		t.Fatal(s.LiveFields, first.Load(), second.Load())
	}
}

// Use the real decoder and command path with a short backoff, without
// opening a device, allocating disk history or resolving a public station.
func recoveryRadio(t *testing.T, url string, delay time.Duration) *radio {
	t.Helper()
	r, err := newRadio(true)
	if err != nil {
		t.Fatal(err)
	}
	h, err := newHistoryPlayer(30)
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(t.Context())
	r.history, r.station, r.generation, r.rewind = h, "custom-loopback", 42, 5
	r.cancel, r.done = cancel, make(chan struct{})
	h.paused = true
	h.setSyncDelay(300)
	r.output.routes.delayMs.Store(300)
	volume := 0.31
	if err := r.apply(request{Op: "volume", Volume: &volume}); err != nil {
		t.Fatal(err)
	}
	go func() { defer close(r.done); h.stream(ctx, url, delay) }()
	return r
}

func TestStreamRecoveryBudgetAndExplicitRetry(t *testing.T) {
	var count atomic.Int32
	var restored atomic.Bool
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		if req.URL.Path != "/chosen" {
			t.Errorf("unexpected switch to %s", req.URL.Path)
		}
		if count.Add(1) == 1 {
			w.Write(fixture[:24000])
			return
		}
		if !restored.Load() {
			http.Error(w, "offline", 503)
			return
		}
		w.Write(fixture[:24000])
		w.(http.Flusher).Flush()
		<-req.Context().Done()
	}))
	defer srv.Close()
	r := recoveryRadio(t, srv.URL+"/chosen", time.Millisecond)
	defer r.close()
	h := r.history
	parked := awaitSnapshot(t, r, func(s reply) bool { return s.StationUnavailable })
	if parked.State != "paused" || parked.RetryAttempt != 0 || parked.RetryLimit != 8 || parked.Duration < 1000 || parked.Playing || count.Load() != 9 {
		t.Fatal(parked.LiveFields, count.Load())
	}
	pos := 500
	if err := r.apply(request{Op: "seek", Position: &pos}); err != nil {
		t.Fatal(err)
	}
	restored.Store(true)
	if err := r.apply(request{Op: "retryStream", Generation: 41}); err != nil {
		t.Fatal(err)
	}
	time.Sleep(40 * time.Millisecond)
	if count.Load() != 9 || r.snapshot(0, nil).Position != pos {
		t.Fatal("retry ran without current generation")
	}
	if err := r.apply(request{Op: "retryStream", Generation: 42}); err != nil {
		t.Fatal(err)
	}
	s := awaitSnapshot(t, r, func(s reply) bool { return s.Duration > parked.Duration && !s.StationUnavailable })
	if r.history != h || s.Position != pos || s.State != "paused" || s.Station != "custom-loopback" || s.Generation != 42 || s.RetryLimit != 0 ||
		s.Volume != 0.31 || s.Rewind != 5 || h.syncDelay != Rate*3/10 || count.Load() != 10 {
		t.Fatal(s.LiveFields, s.Position, s.Volume, count.Load())
	}
	if err := r.apply(request{Op: "retryStream", Generation: 42}); err != nil {
		t.Fatal(err)
	}
	if err := r.apply(request{Op: "stop"}); err != nil {
		t.Fatal(err)
	}
	if got := r.snapshot(0, nil); got.State != "idle" || got.StationUnavailable || got.RetryLimit != 0 || count.Load() != 10 {
		t.Fatal(got.LiveFields, count.Load())
	}
}

func TestStreamRecoveryWakeAndCancel(t *testing.T) {
	var requests atomic.Int32
	held := make(chan struct{})
	released := make(chan struct{})
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		switch requests.Add(1) {
		case 1:
			http.Error(w, "down", 503)
		case 2:
			close(held)
			<-req.Context().Done()
			close(released)
		default:
			w.Write(fixture[:24000])
			w.(http.Flusher).Flush()
			<-req.Context().Done()
		}
	}))
	defer srv.Close()
	r := recoveryRadio(t, srv.URL, time.Hour)
	defer r.close()
	s := awaitSnapshot(t, r, func(s reply) bool { return s.RetryAttempt > 0 })
	if s.RetryAttempt != 2 || s.RetryLimit != 4 || s.StationUnavailable {
		t.Fatal(s.LiveFields)
	}
	for _, signal := range []chan struct{}{held, released} {
		if err := r.apply(request{Op: "retryStream", Generation: r.generation}); err != nil {
			t.Fatal(err)
		}
		select {
		case <-signal:
		case <-time.After(2 * time.Second):
			t.Fatal("retry did not interrupt backoff or request")
		}
	}
	awaitSnapshot(t, r, func(s reply) bool { return s.Duration > 0 && s.RetryLimit == 0 })
	if requests.Load() != 3 {
		t.Fatal(requests.Load())
	}
}

func TestStreamRecoveryStartupFailureAndParkedStop(t *testing.T) {
	for _, established := range []bool{false, true} {
		var requests atomic.Int32
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
			if requests.Add(1) == 1 && established {
				w.Write(fixture[:24000])
				return
			}
			http.Error(w, "offline", 503)
		}))
		defer srv.Close()
		r := recoveryRadio(t, srv.URL, time.Millisecond)
		defer r.close()
		s := awaitSnapshot(t, r, func(s reply) bool { return s.StationUnavailable })
		if !established && (requests.Load() != 4 || s.State != "error" || r.history != nil) {
			t.Fatal(s.LiveFields, requests.Load())
		}
		if err := r.apply(request{Op: "stop"}); err != nil {
			t.Fatal(err)
		}
		select {
		case <-r.done:
		default:
			t.Fatal("producer still running after Stop")
		}
	}
}

// Retuning while a retry is waiting for headers must cancel that request.
// A delayed Retry from the old player cannot replace the new station.
func TestStreamRecoveryRetuneDuringRetry(t *testing.T) {
	var old, current atomic.Int32
	held, released := make(chan struct{}), make(chan struct{})
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		if req.URL.Path == "/new" {
			current.Add(1)
			w.Write(fixture[:24000])
			w.(http.Flusher).Flush()
			<-req.Context().Done()
			return
		}
		switch old.Add(1) {
		case 1:
			http.Error(w, "unavailable", 503)
		case 2:
			close(held)
			<-req.Context().Done()
			close(released)
		default:
			http.Error(w, "unexpected retry", 503)
		}
	}))
	defer srv.Close()
	t.Setenv("A_SPORTS_APP_WEEI_URL", srv.URL+"/new")
	t.Setenv("XDG_CACHE_HOME", t.TempDir())
	r := recoveryRadio(t, srv.URL+"/old", time.Millisecond)
	defer r.close()
	wait := func(ch <-chan struct{}) {
		t.Helper()
		select {
		case <-ch:
		case <-time.After(3 * time.Second):
			t.Fatal("stalled request did not start or cancel")
		}
	}
	wait(held)
	previous := r.generation
	if err := r.apply(request{Op: "tune", Station: "weei-fm", Generation: previous + 1}); err != nil {
		t.Fatal(err)
	}
	wait(released)
	if err := r.apply(request{Op: "retryStream", Generation: previous}); err != nil {
		t.Fatal(err)
	}
	s := awaitSnapshot(t, r, func(s reply) bool { return s.Duration > 0 && s.Playing })
	if s.Station != "weei-fm" || s.Generation != previous+1 || s.RetryLimit != 0 || old.Load() != 2 || current.Load() != 1 {
		t.Fatal(s.LiveFields, old.Load(), current.Load())
	}
}
