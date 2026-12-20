package main

import (
	"slices"
	"testing"
)

func TestClipPeaks(t *testing.T) {
	// A fractional final bin, a negative full-scale sample on the right
	// and a quieter transient 50 ms later on the left.
	a := &FrozenAudio{frames: 3*Rate + 1}
	a.tail = make([]int16, 2*a.frames)
	a.tail[1] = -32768
	a.tail[2*Rate/20] = 16384
	a.tail[len(a.tail)-1] = 8192
	full, detail, err := a.ClipPeaks(t.Context())
	if err != nil || len(full) != peakCount || len(detail) != 301 {
		t.Fatal(err, len(full), len(detail))
	}
	if full[0] != 1 || full[peakCount-1] != .25 || detail[0] != 255 ||
		detail[5] != 128 || detail[300] != 64 || slices.Max(detail[6:300]) != 0 {
		t.Fatal(full, detail)
	}
}
