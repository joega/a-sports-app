package main

import (
	"bufio"
	"bytes"
	"errors"
	"io"
	"slices"
	"testing"
	"testing/iotest"
)

// The first 3 KB of the 80 kbit/s fixture cover the 250 ms jitter buffer,
// including ID3 and a following header. Don't wait for another network read.
func TestMP3Startup(t *testing.T) {
	var samples int
	stop := errors.New("startup complete")
	body := io.MultiReader(bytes.NewReader(fixture[:3000]), noReadAhead{t})
	err := decode(bufio.NewReaderSize(body, 32768), func(pcm []int16, rate int) error {
		samples += len(pcm) / 2
		if samples >= rate/4 {
			return stop
		}
		return nil
	})
	if !errors.Is(err, stop) {
		t.Fatalf("decoded %d samples before %v", samples, err)
	}
}

type noReadAhead struct{ t *testing.T }

func (r noReadAhead) Read([]byte) (int, error) {
	r.t.Fatal("waited for more than 3000 bytes before filling the jitter buffer")
	return 0, io.EOF
}

// Compare against the original full-lookahead path by supplying all bytes
// at once, then force the short path on every frame after synchronization.
func TestMP3FragmentedPlayback(t *testing.T) {
	play := func(source io.Reader) []int16 {
		var result []int16
		err := decode(bufio.NewReaderSize(source, len(fixture)), func(pcm []int16, rate int) error {
			result = append(result, pcm...)
			return nil
		})
		if !errors.Is(err, io.EOF) || len(result) == 0 {
			t.Fatalf("decoded %d samples, error %v", len(result), err)
		}
		return result
	}
	want := play(bytes.NewReader(fixture))
	got := play(iotest.OneByteReader(bytes.NewReader(fixture)))
	if !slices.Equal(got, want) {
		t.Fatalf("fragmented playback changed PCM (%d vs %d samples)", len(got), len(want))
	}
}

// A station can splice individually tagged MP3 segments into a continuous
// stream. Model the desktop fixture's 100 ms deliveries without wall-clock
// sleeps. Look for lost audio or a decoder read that drains the startup buffer.
func TestMP3TaggedSegments(t *testing.T) {
	const segments = 3
	var reference []int16
	err := decode(bufio.NewReaderSize(bytes.NewReader(fixture), 32768), func(pcm []int16, rate int) error {
		reference = append(reference, pcm...)
		return nil
	})
	if !errors.Is(err, io.EOF) || len(reference) == 0 {
		t.Fatal("single segment", err)
	}
	var sources []io.Reader
	for range segments {
		sources = append(sources, bytes.NewReader(fixture))
	}
	r := &pacedMP3{source: io.MultiReader(sources...)}
	samples := 0
	mismatch := -1
	err = decode(bufio.NewReaderSize(r, 32768), func(pcm []int16, rate int) error {
		offset := 2 * samples % len(reference)
		if mismatch < 0 && (offset+len(pcm) > len(reference) || !slices.Equal(reference[offset:offset+len(pcm)], pcm)) {
			mismatch = samples
		}
		samples += len(pcm) / 2
		r.decodedMs = samples * 1000 / rate
		return nil
	})
	if !errors.Is(err, io.EOF) {
		t.Fatal(err)
	}
	t.Logf("decoded %d ms, largest gap %d ms at byte %d", r.decodedMs, r.lag, r.at)
	if want := segments * len(reference) / 2; samples != want || mismatch >= 0 {
		t.Fatalf("decoded %d frames, expected %d, first PCM mismatch at %d", samples, want, mismatch)
	}
	if r.lag >= startupFrames*1000/Rate {
		t.Fatalf("decoder needed %d ms of lead at byte %d", r.lag, r.at)
	}
}

type pacedMP3 struct {
	source                   io.Reader
	sent, decodedMs, lag, at int
}

func (p *pacedMP3) Read(b []byte) (int, error) {
	n, err := p.source.Read(b[:min(len(b), 1000)])
	if gap := p.sent/10 - p.decodedMs; n > 0 && gap > p.lag {
		p.lag, p.at = gap, p.sent
	}
	p.sent += n
	return n, err
}
