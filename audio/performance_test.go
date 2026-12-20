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
