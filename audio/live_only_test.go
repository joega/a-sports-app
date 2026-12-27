package main

import (
	"bufio"
	"bytes"
	"encoding/binary"
	"errors"
	"os"
	"testing"
)

// Keep one ADTS decoder open across arbitrarily many copies of the short
// local tone. A bufio refill may split a packet or the fixture boundary.
type loopingAAC struct {
	tone []byte
	pos  int
}

func (r *loopingAAC) Read(dst []byte) (int, error) {
	n := copy(dst, r.tone[r.pos:])
	r.pos = (r.pos + n) % len(r.tone)
	return n, nil
}

// Compare the live-only callback with the converted decoder output through
// many PCM ring wraps. This is a sample clock, not a device or network test.
func TestLiveOnlyAACContinuity(t *testing.T) {
	seconds := 12
	long := os.Getenv("A_SPORTS_APP_LIVE_SOAK") == "1"
	if long {
		seconds = 6 * 60 * 60
	}
	tone, err := os.ReadFile("testdata/tone.aac")
	if err != nil || len(tone) == 0 {
		t.Fatalf("reading AAC fixture: %v", err)
	}
	p, err := newHistoryPlayer(Seconds)
	if err != nil {
		t.Fatal(err)
	}
	defer p.Close()
	p.configureRewind(0)
	p.EnableWaveform()
	p.volume = 1
	var conv converter
	var out [block * 4]byte
	var expected [2 * recent]int16
	var received int64
	stop := errors.New("completed sample window")
	target := int64(seconds) * Rate
	write := func(pcm []int16) error {
		start := received % recent
		received += int64(len(pcm) / 2)
		if received-p.played > recent {
			t.Fatal("reference ring overflow")
		}
		n := copy(expected[2*start:], pcm)
		copy(expected[:], pcm[n:])
		if err := p.Append(pcm); err != nil {
			return err
		}
		for p.end-p.played >= startupFrames+block {
			from := p.played
			p.Render(out[:])
			if p.played != from+block || p.cursor != p.played || p.rebuffering {
				t.Fatalf("unexpected playback gap at frame %d", from)
			}
			for i, v := range expected[2*(from%recent):][:block*2] {
				if int16(binary.LittleEndian.Uint16(out[i*2:])) != v {
					t.Fatalf("sample mismatch at frame %d channel %d", from+int64(i/2), i%2)
				}
			}
			if p.played == target {
				return stop
			}
		}
		return nil
	}
	reader := &loopingAAC{tone: tone}
	err = decode(bufio.NewReaderSize(reader, 32768), func(pcm []int16, rate int) error {
		return conv.push(write, pcm, rate)
	})
	if !errors.Is(err, stop) {
		t.Fatal(err)
	}
	if p.played != target || !p.liveOnly || !p.deferred || p.disk != nil {
		t.Fatalf("unexpected final live-only state after %d frames", p.played)
	}
	for _, page := range p.packets.pages {
		if page != nil {
			t.Fatal("steady live-only playback retained a compressed history page")
		}
	}
	t.Logf("matched %d stereo frames over %d seconds", p.played, seconds)
	checkLiveOnlyPause(t, p, long)
}

// Exercise Pause after the sample-clock run, including eviction at the
// temporary 15-minute boundary. Resume must read real Opus history before
// Go live discards it and returns to the short PCM path.
func checkLiveOnlyPause(t *testing.T, p *Player, long bool) {
	t.Helper()
	r := radio{history: p, rewind: 0}
	command := func(op string) {
		t.Helper()
		if err := r.apply(request{Op: op}); err != nil {
			t.Fatal(err)
		}
	}
	command("pause")
	held := p.cursor
	seconds := 4
	if long {
		seconds = 15*60 + 2
	}
	feed(t, p, seconds)
	oldest := max(held, p.end-15*60*Rate)
	retained := p.end - oldest
	if p.first() != oldest || p.cursor != oldest || p.liveOnly || !p.paused || p.disk != nil {
		t.Fatalf("temporary history: floor=%d cursor=%d want=%d", p.first(), p.cursor, oldest)
	}
	command("play")
	out := make([]byte, 4*block)
	p.Render(out)
	if p.cursor != oldest+block || bytes.Equal(out, make([]byte, len(out))) {
		t.Fatal("resume did not play the oldest retained audio")
	}
	command("live")
	if err := p.Append(make([]int16, 2*block)); err != nil {
		t.Fatal(err)
	}
	if !p.liveOnly || !p.deferred || p.end-p.cursor != Rate/8+block {
		t.Fatal("failed to return to Live only")
	}
	for _, page := range p.packets.pages {
		if page != nil {
			t.Fatal("Go live retained temporary compressed history")
		}
	}
	t.Logf("resumed after %ds pause with %.2fs retained, then released history", seconds, float64(retained)/Rate)
}

// Compare a deferred waveform with all retained PCM blocks, including
// a partial first block and audio crossing the end of the circular buffer.
func TestLiveOnlyDeferredPeaks(t *testing.T) {
	for _, transition := range []string{"pause", "rewind", "backlog"} {
		t.Run(transition, func(t *testing.T) {
			p := newTestPlayer(t, Seconds)
			p.configureRewind(0)
			p.EnableWaveform()
			var samples stereo
			appendBlock := func(i int64) {
				samples[1] = -int16(i + 1)
				if err := p.Append(samples[:]); err != nil {
					t.Fatal(err)
				}
			}
			for i := int64(0); i < 205; i++ {
				p.cursor = max(0, p.end-12*block+17)
				appendBlock(i)
			}
			if p.peaks == nil || cap(p.peaks) != 0 {
				t.Fatal("steady live retained a peak ring")
			}
			r := radio{history: p, rewind: 0}
			switch transition {
			case "pause":
				if err := r.apply(request{Op: "pause"}); err != nil {
					t.Fatal(err)
				}
			case "rewind":
				p.configureRewind(5)
			case "backlog":
				for i := int64(205); i < 320; i++ {
					appendBlock(i)
				}
				if p.deferred {
					t.Fatal("did not leave the short PCM path")
				}
				if err := r.apply(request{Op: "pause"}); err != nil {
					t.Fatal(err)
				}
			}
			var bins [peakCount]uint16
			p.waveform(bins[:])
			if len(p.peaks) == 0 {
				t.Fatal("no peaks on the first seekable snapshot")
			}
			for i := p.first() / block; i < p.end/block; i++ {
				if got := p.peaks[i%p.packets.slots]; got != uint16(i+1) {
					t.Fatalf("frame %d peak %d", i, got)
				}
			}
			if err := r.apply(request{Op: "live"}); err != nil {
				t.Fatal(err)
			}
			appendBlock(p.end / block)
			if cap(p.peaks) != 0 {
				t.Fatal("retained peak ring after Go live")
			}
		})
	}
}
