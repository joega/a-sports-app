package main

import (
	"bytes"
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"slices"
	"sync/atomic"
	"testing"
	"time"
)

func TestLocalFormats(t *testing.T) {
	tone, err := os.ReadFile("testdata/tone.aac")
	if err != nil {
		t.Fatal(err)
	}
	ts, err := os.ReadFile("testdata/tone.ts")
	if err != nil {
		t.Fatal(err)
	}
	mux := http.NewServeMux()
	mux.HandleFunc("/segment.ts", func(w http.ResponseWriter, _ *http.Request) { w.Write(ts) })
	mux.HandleFunc("/mp3", func(w http.ResponseWriter, _ *http.Request) { w.Write(fixture[:30000]) })
	mux.HandleFunc("/tone", func(w http.ResponseWriter, _ *http.Request) { w.Write(tone) })
	mux.HandleFunc("/joined", func(w http.ResponseWriter, _ *http.Request) {
		// Live relays can start in the middle of a frame without a useful MIME type.
		w.Header().Set("Content-Type", "application/octet-stream")
		w.Write(tone[43:])
	})
	mux.HandleFunc("/master", func(w http.ResponseWriter, _ *http.Request) {
		fmt.Fprint(w, "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=48000\nlist.m3u8\n")
	})
	mux.HandleFunc("/list.m3u8", func(w http.ResponseWriter, _ *http.Request) {
		fmt.Fprint(w, "#EXTM3U\n#EXT-X-TARGETDURATION:1\n#EXT-X-MEDIA-SEQUENCE:18\n#EXTINF:0.6,\ntone\n#EXTINF:0.6,\nsegment.ts\n#EXT-X-ENDLIST\n")
	})
	server := httptest.NewServer(mux)
	defer server.Close()
	for _, tc := range []struct {
		format, path string
		seconds      float64
	}{{"MP3", "mp3", 2.95}, {"AAC", "tone", .62}, {"AAC mid-frame", "joined", .60}, {"HLS", "master", 1.24}} {
		t.Run(tc.format, func(t *testing.T) {
			p := newHistoryPlayer(5)
			p.EnableWaveform()
			h := playlistCursor{}
			var conv converter
			err := h.receive(t.Context(), server.URL+"/"+tc.path, func(s []int16, rate int) error { return conv.push(p.Append, s, rate) })
			if !errors.Is(err, io.EOF) {
				t.Fatal(err)
			}
			d := float64(p.end) / Rate
			if d < tc.seconds-.1 || d > tc.seconds+.1 || slices.Max(p.peaks) < 500 {
				t.Fatalf("bad decode: %.2fs, peak %d", d, slices.Max(p.peaks))
			}
			if tc.format == "HLS" && h.next != 20 {
				t.Fatal("missing sequence")
			}
		})
	}
}

func TestDiskWrapAndPlayback(t *testing.T) {
	p := newHistoryPlayer(5)
	if err := p.UseDiskHistory(t.TempDir()); err != nil {
		t.Fatal(err)
	}
	defer p.Close()
	p.paused = true
	var buf packet
	for i := 1; i <= 600; i++ {
		for j := range buf {
			buf[j] = int16(i * 2)
		}
		if err := p.Append(buf[:]); err != nil {
			t.Fatal(err)
		}
	}
	if p.cursor != 7*Rate || p.end != 12*Rate {
		t.Fatal("retained window", p.cursor, p.end)
	}
	info, err := p.disk.file.Stat()
	if err != nil || info.Size() != int64(len(p.packets.pages)*pageBytes) {
		t.Fatal("disk ring size", info, err)
	}
	out := make([]byte, block*4)
	p.Render(out)
	if p.played != 0 {
		t.Fatal("playback advanced while paused")
	}
	p.paused = false
	p.volume = .5
	for i := 351; i <= 600; i++ {
		deadline := time.Now().Add(2 * time.Second)
		for {
			_, _, before := p.Stats()
			p.Render(out)
			_, _, after := p.Stats()
			if before != after {
				break
			}
			if time.Now().After(deadline) {
				t.Fatal("stuck at", i)
			}
			time.Sleep(time.Millisecond)
		}
		if got := binary.LittleEndian.Uint16(out); int(got) != i {
			t.Fatalf("block %d decoded %d", i, got)
		}
	}
}

func awaitSnapshot(t *testing.T, r *radio, match func(reply) bool) reply {
	t.Helper()
	deadline := time.Now().Add(6 * time.Second)
	for {
		r.tick()
		s := r.snapshot(0, nil)
		if match(s) {
			return s
		}
		if time.Now().After(deadline) {
			t.Fatalf("stuck in %s at %d/%d: %s", s.State, s.Position, s.Duration, s.Error)
		}
		time.Sleep(10 * time.Millisecond)
	}
}

func TestLiveControlsAndDeviceLoss(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		if req.URL.Path == "/down" {
			http.Error(w, "offline", 503)
			return
		}
		w.Write(fixture)
		w.(http.Flusher).Flush()
		<-req.Context().Done()
	}))
	defer server.Close()
	t.Setenv("A_SPORTS_APP_WEEI_URL", server.URL+"/down")
	t.Setenv("A_SPORTS_APP_WBZ_URL", server.URL)
	r, err := newRadio(true)
	if err != nil {
		t.Fatal(err)
	}
	defer r.close()
	apply := func(c request) reply {
		t.Helper()
		if err := r.apply(c); err != nil {
			t.Fatal(err)
		}
		return r.snapshot(1, nil)
	}
	apply(request{Op: "tune", Station: "weei-fm", Generation: 1})
	awaitSnapshot(t, r, func(s reply) bool { return s.State == "interrupted" })
	apply(request{Op: "tune", Station: "wbz-fm", Generation: 2})
	if r.apply(request{Op: "tune", Station: "weei-fm", Generation: 1}) == nil {
		t.Fatal("accepted stale tune")
	}
	s := awaitSnapshot(t, r, func(s reply) bool { return s.Playing && s.Position > 0 && s.Duration > 60000 })
	if s.Generation != 2 || s.Station != "wbz-fm" {
		t.Fatal("old generation")
	}
	paused := apply(request{Op: "pause"})
	time.Sleep(80 * time.Millisecond)
	if got := apply(request{Op: "hello"}); got.State != "paused" || got.Position != paused.Position || got.Playing {
		t.Fatal("pause drift")
	}
	pos := 30000
	if got := apply(request{Op: "seek", Position: &pos}); got.Position != pos || got.Playing {
		t.Fatal("paused seek")
	}
	volume := 0.
	if got := apply(request{Op: "volume", Volume: &volume}); got.Volume != 0 || slices.Max(got.Peaks) == 0 {
		t.Fatal("mute")
	}
	apply(request{Op: "play"})
	awaitSnapshot(t, r, func(s reply) bool { return s.Position > pos })
	if got := apply(request{Op: "live"}); got.Duration-got.Position > 130 {
		t.Fatal("live edge")
	}
	if err := r.output.device.Stop(); err != nil {
		t.Fatal(err)
	}
	got := awaitSnapshot(t, r, func(s reply) bool { return s.State == "error" })
	if got.Playing || got.Error == "" || r.history != nil {
		t.Fatal("device failure not retired")
	}
	if got := apply(request{Op: "stop"}); got.State != "idle" || got.Generation != 2 || got.Duration != 0 {
		t.Fatal("stop")
	}
}

func TestReconnectPreservesPause(t *testing.T) {
	var tries atomic.Int32
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		switch tries.Add(1) {
		case 1, 3:
			w.Write(fixture[:10000])
		default:
			http.Error(w, "down", 503)
		}
	}))
	defer srv.Close()
	p := newHistoryPlayer(10)
	p.paused = true
	ctx, cancel := context.WithTimeout(t.Context(), 3*time.Second)
	defer cancel()
	p.stream(ctx, srv.URL, time.Millisecond)
	if tries.Load() != 4 || !p.failed || !p.paused || p.cursor != 0 || p.end < Rate*17/10 {
		t.Fatal(tries.Load(), p.failed, p.cursor, p.end)
	}
}

func TestIcyAndStalledStream(t *testing.T) {
	rd := &icyReader{r: bytes.NewBufferString("abc\x01StreamTitle='A';def\x00"), interval: 3, left: 3}
	got, err := io.ReadAll(rd)
	if err != nil || string(got) != "abcdef" {
		t.Fatal(string(got), err)
	}
	p := newHistoryPlayer(5)
	err = p.attempt(t.Context(), func(ctx context.Context, _ sampleSink) error { <-ctx.Done(); return ctx.Err() }, 10*time.Millisecond)
	if err == nil || errors.Is(err, context.Canceled) {
		t.Fatal("missed stalled input")
	}
}

func TestLivePipe(t *testing.T) {
	r, err := newRadio(true)
	if err != nil {
		t.Fatal(err)
	}
	srv := httptest.NewServer(http.NotFoundHandler())
	defer srv.Close()
	t.Setenv("A_SPORTS_APP_WEEI_URL", srv.URL+"/secret")
	in := bytes.NewBufferString(`{"v":1,"id":1,"op":"hello"}
{"v":1,"id":2,"op":"tune","stationId":"weei-fm","generation":1}
{"v":1,"id":3,"op":"stop"}
{"v":1,"id":4,"op":"quit"}
`)
	var out bytes.Buffer
	if err := serve(r, in, &out); err != nil {
		t.Fatal(err)
	}
	if bytes.Contains(out.Bytes(), []byte("secret")) {
		t.Fatal("leaked station address")
	}
	dec := json.NewDecoder(&out)
	for id := uint64(1); id <= 4; {
		var got reply
		if err := dec.Decode(&got); err != nil {
			t.Fatal(err)
		}
		if got.ID == 0 {
			continue
		}
		if got.ID != id || !got.OK || got.LiveFields == nil || len(got.Peaks) != peakCount {
			t.Fatal("invalid reply", id)
		}
		if id == 1 && got.Generation != 0 || id > 1 && got.Generation != 1 || id != 2 && got.State != "idle" || id == 2 && got.Station != "weei-fm" {
			t.Fatal(got.LiveFields)
		}
		id++
	}
}
