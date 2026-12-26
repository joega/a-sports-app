package main

import (
	"bufio"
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
	if os.Getenv("A_SPORTS_APP_LIVE_SOAK") == "1" {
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
}
