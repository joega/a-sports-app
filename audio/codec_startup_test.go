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
