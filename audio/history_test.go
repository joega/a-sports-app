package main

import (
	"bytes"
	"encoding/binary"
	"math"
	"testing"
)

func newTestPlayer(t *testing.T, seconds int) *Player {
	t.Helper()
	p, err := newHistoryPlayer(seconds)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(p.Close)
	return p
}
func tone(i int) int16 { return int16(12000 * math.Sin(2*math.Pi*437*float64(i)/Rate)) }
func feed(t *testing.T, p *Player, seconds int) {
	t.Helper()
	var pcm stereo
	for i := 0; i < seconds*Rate; i += block {
		for j := 0; j < block; j++ {
			pcm[j*2] = tone(i + j)
			pcm[j*2+1] = -pcm[j*2]
		}
		if err := p.Append(pcm[:]); err != nil {
			t.Fatal(err)
		}
	}
}

// A seek can start between compressed frames. Verify alignment through
// the packet wrap and across the transition to the original PCM tail.
func TestOpusWrapAndSeek(t *testing.T) {
	p := newTestPlayer(t, 5)
	p.paused = true
	feed(t, p, 7)
	out := make([]byte, 4*Rate)
	p.Render(out)
	if !bytes.Equal(out, make([]byte, len(out))) {
		t.Fatal("audible while paused")
	}
	if end, cur, played := p.Stats(); end != 7*Rate || cur != 2*Rate || played != 0 {
		t.Fatal(end, cur, played)
	}
	p.paused = false
	for _, pos := range []int64{2 * Rate, 4*Rate + 43, 5*Rate + 111, 3*Rate + 29} {
		seekFrame(p, pos)
		p.Render(out)
		for i := 0; i < Rate; i += 173 {
			got := int16(binary.LittleEndian.Uint16(out[i*4:]))
			want := tone(int(pos) + i)
			if math.Abs(float64(got)-float64(want)) > 1800 {
				t.Fatalf("at %d + %d got %d want near %d", pos, i, got, want)
			}
		}
	}
}
func seekFrame(p *Player, pos int64) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.cursor = max(p.first(), min(pos, p.end))
	p.warm()
}
func TestGainAndMute(t *testing.T) {
	p := newTestPlayer(t, 1)
	pcm := make([]int16, 2*block)
	for i := range pcm {
		pcm[i] = 1234
	}
	for _, part := range [][]int16{pcm[:8], pcm[8:]} {
		if err := p.Append(part); err != nil {
			t.Fatal(err)
		}
	}
	p.volume = .5
	out := make([]byte, 4)
	p.Render(out)
	if binary.LittleEndian.Uint16(out) != 617 {
		t.Fatal(out)
	}
	p.volume = 0
	p.Render(out)
	if binary.LittleEndian.Uint32(out) != 0 {
		t.Fatal(out)
	}
}
func TestHistoryGrowsOnDemand(t *testing.T) {
	p := newTestPlayer(t, Seconds)
	pages := func() int {
		n := 0
		for _, page := range p.packets.pages {
			if page != nil {
				n++
			}
		}
		return n
	}
	if pages() != 0 {
		t.Fatal("preallocated history")
	}
	feed(t, p, 9)
	if pages() != 2 {
		t.Fatal(pages())
	}
}
