package main

import (
	"bytes"
	"context"
	"encoding/binary"
	"errors"
	"io"
	"math"
	"testing"
	"time"

	mp3decoder "github.com/hajimehoshi/go-mp3"
)

func TestSonosStream(t *testing.T) {
	ctx, cancel := context.WithCancel(t.Context())
	defer cancel()
	var audio bytes.Buffer
	samples := 0
	const blocks = 36
	start := time.Now()
	err := sonosStream(func(out, _ []byte, frames uint32) {
		if frames != 1152 || len(out) != int(frames*4) {
			t.Fatal("unexpected block")
		}
		// Each channel has a different tone. Include silence at the end to
		// exercise the paused and muted paths, without real speaker access.
		for i := 0; i < len(out); i += 4 {
			for ch, hz := range []float64{500, 1500} {
				var sample int16
				if samples < 24*1152 {
					sample = int16(18000 * math.Sin(2*math.Pi*hz*float64(samples)/Rate))
				}
				binary.LittleEndian.PutUint16(out[i+2*ch:], uint16(sample))
			}
			samples++
		}
		if samples == blocks*1152 {
			cancel()
		}
	})(ctx, &audio)
	if !errors.Is(err, context.Canceled) || time.Since(start) < (blocks-1)*24*time.Millisecond {
		t.Fatal("stream pacing", err)
	}
	if audio.Len() != blocks*384 {
		t.Fatalf("128 kb/s stream produced %d bytes", audio.Len())
	}
	decoder, err := mp3decoder.NewDecoder(bytes.NewReader(audio.Bytes()))
	if err != nil {
		t.Fatal(err)
	}
	pcm, err := io.ReadAll(decoder)
	if err != nil || decoder.SampleRate() != Rate || len(pcm) != blocks*1152*4 {
		t.Fatal("MP3 decode", err, len(pcm))
	}
	for ch, want := range []int{50, 150} {
		var crossings int
		var prev int16
		for i := Rate / 10; i < Rate/5; i++ {
			v := int16(binary.LittleEndian.Uint16(pcm[i*4+2*ch:]))
			if v > 0 && prev <= 0 {
				crossings++
			}
			prev = v
		}
		if crossings < want-3 || crossings > want+3 {
			t.Fatalf("channel %d tone: %d crossings, want %d", ch, crossings, want)
		}
	}
	for i := len(pcm) - 4*1152; i < len(pcm); i += 2 {
		v := int16(binary.LittleEndian.Uint16(pcm[i:]))
		if v > 8 || v < -8 {
			t.Fatal("audio persisted after mute")
		}
	}
}

func TestSonosStreamWriteError(t *testing.T) {
	r, w := io.Pipe()
	r.Close()
	defer w.Close()
	err := sonosStream(func(out, _ []byte, _ uint32) { clear(out) })(t.Context(), w)
	if !errors.Is(err, io.ErrClosedPipe) {
		t.Fatal(err)
	}
}
