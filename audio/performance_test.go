package main

import (
	"slices"
	"testing"
)

// Rendering needs the same lock as waveform aggregation.
func BenchmarkFullWaveform(b *testing.B) {
	p := Player{capacity: Seconds * Rate, end: Seconds * Rate, peaks: make([]uint16, Seconds*50+preroll+2)}
	var bins [peakCount]uint16
	b.ReportAllocs()
	for b.Loop() {
		p.mu.Lock()
		p.waveform(bins[:])
		p.mu.Unlock()
	}
}

func BenchmarkRenderLive(b *testing.B) {
	p := Player{end: block, volume: .75}
	var out [block * 4]byte
	b.ReportAllocs()
	for b.Loop() {
		p.cursor = 0
		p.Render(out[:])
	}
}

func TestProgressGate(t *testing.T) {
	for _, interval := range []int{0, 2, 10} {
		g := progressGate{interval: interval}
		f := reply{LiveFields: &LiveFields{State: "playing"}, OK: true, ID: 1, dvrFields: &dvrFields{}}
		if !g.send(f) {
			t.Fatal("lost hello")
		}
		f.ID = 0
		for i := 1; i <= 20; i++ {
			f.Position += 100
			f.Duration += 100
			if g.send(f) != (interval == 0 || i%interval == 0) {
				t.Fatalf("interval %d, tick %d", interval, i)
			}
		}
		for _, update := range []func(*reply){
			func(s *reply) { s.ID = 2 },
			func(s *reply) { s.Output = &outputSnapshot{} },
			func(s *reply) { s.Library = &librarySnapshot{} },
			func(s *reply) { s.Result = &libraryResult{} },
			func(s *reply) { s.Previewing = true },
			func(s *reply) { s.Metadata = "New show" },
			func(s *reply) { s.State = "interrupted" },
			func(s *reply) { s.State = "error" },
			func(s *reply) { s.OK = false },
		} {
			g.send(reply{ID: 1, OK: true, LiveFields: &LiveFields{State: "playing"}, dvrFields: &dvrFields{}})
			event := reply{OK: true, LiveFields: &LiveFields{State: "playing"}, dvrFields: &dvrFields{}}
			update(&event)
			if !g.send(event) {
				t.Fatalf("suppressed event at interval %d: %+v %+v", interval, event, event.LiveFields)
			}
		}
	}
}

func TestVisibleSavedAndPreviewProgress(t *testing.T) {
	g := progressGate{interval: 2}
	for _, d := range []*dvrFields{{SavedID: "game"}, {Previewing: true}} {
		f := reply{OK: true, LiveFields: &LiveFields{State: "playing"}, dvrFields: d}
		if !g.send(f) || !g.send(f) {
			t.Fatal("visible editor or saved playhead throttled")
		}
	}
}

// One iteration produces and spills 5.12 seconds of audio. Follow the live
// cursor through enough pages to warm the three slots used by read-ahead.
func BenchmarkRewindPage(b *testing.B) {
	p, err := newHistoryPlayer(30)
	if err != nil {
		b.Fatal(err)
	}
	defer p.Close()
	if err := p.UseDiskHistory(b.TempDir()); err != nil {
		b.Fatal(err)
	}
	var pcm stereo
	appendPage := func() {
		for range pageSize {
			p.cursor = p.end
			if err := p.Append(pcm[:]); err != nil {
				b.Fatal(err)
			}
		}
		if p.disk.failed {
			b.Fatal("disk fallback")
		}
	}
	for range 4 {
		appendPage()
	}
	b.ReportAllocs()
	for b.Loop() {
		appendPage()
	}
}

// One second of routine background ticks with a full 30-minute rewind window.
// Include the DVR session and exclude JSON encoding and audio decoding.
func BenchmarkBackgroundProgress(b *testing.B) {
	benchmarkBackgroundProgress(b, false)
}

func BenchmarkBackgroundDeferred(b *testing.B) {
	benchmarkBackgroundProgress(b, true)
}

func benchmarkBackgroundProgress(b *testing.B, deferred bool) {
	h := &Player{capacity: Seconds * Rate, end: Seconds * Rate, peaks: make([]uint16, Seconds*50+preroll+2)}
	d := &dvrSession{radio: &radio{history: h, output: &player{}}}
	g := progressGate{interval: 10, deferPeaks: deferred}
	d.nextReply(1, nil, nil, &g)
	b.ReportAllocs()
	for b.Loop() {
		for range 10 {
			s, send := d.nextReply(0, nil, nil, &g)
			if send && (s.PeaksDeferred != deferred || (len(s.Peaks) == peakCount) == deferred) {
				b.Fatal("unexpected waveform delivery")
			}
		}
	}
}

func BenchmarkDiskStartup(b *testing.B) {
	dir := b.TempDir()
	b.ReportAllocs()
	for b.Loop() {
		p := Player{packets: newHistory(Seconds*50 + preroll + 2)}
		if err := p.UseDiskHistory(dir); err != nil {
			b.Fatal(err)
		}
		p.Close()
	}
}

func (r *radio) snapshot(id uint64, err error) reply {
	s, _ := r.nextReply(id, err, nil, &progressGate{})
	return s
}

func (d *dvrSession) snapshot(id uint64, err error) reply {
	s, _ := d.nextReply(id, err, nil, &progressGate{})
	return s
}

func TestBackgroundWaveformDelivery(t *testing.T) {
	h := &Player{capacity: Rate, end: block, peaks: []uint16{16384}}
	d := &dvrSession{radio: &radio{history: h, output: &player{}}}
	g := progressGate{interval: 10}
	check := func(id uint64, outputs *outputSnapshot, want bool) {
		t.Helper()
		s, send := d.nextReply(id, nil, outputs, &g)
		if send != want || (!send && s.Peaks != nil) || (send && (len(s.Peaks) != peakCount || s.Peaks[0] != .5 || s.Output != outputs)) {
			t.Fatalf("send=%v, want %v, peaks=%v", send, want, s.Peaks)
		}
	}
	check(1, nil, true)
	for range 9 {
		check(0, nil, false)
	}
	check(0, nil, true)
	check(0, &outputSnapshot{}, true)
	h.title = "New show"
	check(0, nil, true)
	d.result = &libraryResult{Action: "export"}
	check(0, nil, true)
	check(0, nil, false)
}

func TestHiddenWaveformResumesOnCommand(t *testing.T) {
	h := &Player{capacity: Rate, end: block, peaks: []uint16{16384}}
	d := &dvrSession{radio: &radio{history: h, output: &player{}}}
	g := progressGate{interval: 10, deferPeaks: true}
	d.nextReply(1, nil, nil, &g)
	h.title = "Changed while hidden"
	h.peaks[0] = 8192
	frame, send := d.nextReply(0, nil, nil, &g)
	if !send || !frame.PeaksDeferred || frame.Peaks != nil || frame.Metadata != h.title || frame.Duration == 0 {
		t.Fatal("hidden updates must keep metadata and time without building peaks")
	}
	frame, send = d.nextReply(2, nil, nil, &g)
	if !send || frame.PeaksDeferred || len(frame.Peaks) != peakCount || frame.Peaks[0] != .25 {
		t.Fatal("command did not refresh the visible waveform")
	}
}

func BenchmarkVisibleLiveOnly(b *testing.B) {
	h := &Player{capacity: Seconds * Rate, end: Rate, liveOnly: true, packets: newHistory(Seconds * 50), peaks: make([]uint16, Seconds*50)}
	r := &radio{history: h, output: &player{}, manager: &outputManager{}}
	r.manager.ready.Store(true)
	d := &dvrSession{radio: r}
	g := progressGate{interval: 2}
	d.nextReply(1, nil, nil, &g)
	b.ReportAllocs()
	for b.Loop() {
		for range 10 {
			d.nextReply(0, nil, nil, &g)
		}
	}
}

func TestLiveOnlyHeartbeat(t *testing.T) {
	h := newTestPlayer(t, Seconds)
	h.configureRewind(0)
	h.EnableWaveform()
	feed(t, h, 1)
	r := &radio{history: h, output: &player{}, manager: &outputManager{}}
	r.manager.ready.Store(true)
	d := &dvrSession{radio: r}
	g := progressGate{interval: 2}
	check := func(id uint64, want bool) reply {
		t.Helper()
		s, send := d.nextReply(id, nil, nil, &g)
		if send != want {
			t.Fatalf("sent=%t expected=%t", send, want)
		}
		return s
	}
	check(1, true)
	for range 9 {
		check(0, false)
	}
	s := check(0, true)
	if len(s.Peaks) != peakCount || slices.Max(s.Peaks) != 0 || !s.Playing {
		t.Fatal("unexpected Live only heartbeat")
	}
	h.title = "Next show"
	check(0, true)
	check(2, true)
	h.interrupted = true
	check(0, true)
	h.interrupted = false
	check(0, true)
	d.result = &libraryResult{Action: "export"}
	check(0, true)
	if err := r.apply(request{Op: "pause"}); err != nil {
		t.Fatal(err)
	}
	if s := check(0, true); s.Duration == 0 || slices.Max(s.Peaks) == 0 {
		t.Fatal("temporary history was not immediately visible")
	}
	check(0, false)
	check(0, true)
}
