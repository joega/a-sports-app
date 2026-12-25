package main

import "testing"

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
