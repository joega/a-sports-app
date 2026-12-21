package main

import (
	"context"
	"encoding/binary"
	"io"
	"net/http"
	"time"

	"github.com/braheezy/shine-mp3/pkg/mp3"
	"github.com/gen2brain/malgo"
	"github.com/joega/a-sports-app/audio/internal/relay"
)

// MPEG-1 Layer III has 1152 samples per channel per frame. Pull one
// complete stereo frame every 24 ms, even if the speaker reads ahead.
// Sonos receives the app's rendered mix, never a URL to the original media.
func sonosStream(render malgo.DataProc) relay.Stream {
	return func(ctx context.Context, w io.Writer) error {
		const frames = 1152
		enc := mp3.NewEncoder(Rate, 2)
		var raw [frames * frameSize]byte
		var pcm [frames * 2]int16
		tick := time.NewTicker(time.Second * frames / Rate)
		defer tick.Stop()
		for {
			select {
			case <-ctx.Done():
				return ctx.Err()
			case <-tick.C:
				render(raw[:], nil, frames)
				for i := range pcm {
					pcm[i] = int16(binary.LittleEndian.Uint16(raw[i*2:]))
				}
				encoded, n := enc.EncodeBufferInterleaved(pcm[:])
				if _, err := w.Write(encoded[:n]); err != nil {
					return err
				}
				if f, ok := w.(http.Flusher); ok {
					f.Flush()
				}
			}
		}
	}
}
