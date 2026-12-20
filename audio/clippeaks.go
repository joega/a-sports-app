package main

import (
	"context"
	"math"
)

// ClipPeaks builds both views in one decode of the immutable source. Keep
// ten milliseconds per detail bin (five per nudge), capped by the two-minute
// freeze limit. uint16 keeps the 8-bit peaks numeric in JSON instead of base64.
func (a *FrozenAudio) ClipPeaks(ctx context.Context) ([]float64, []uint16, error) {
	overview := make([]float64, peakCount)
	bins := (a.frames + Rate/100 - 1) / (Rate / 100)
	detail := make([]uint16, bins)
	var frame int64
	err := a.Walk(ctx, 0, a.frames, func(pcm []int16) {
		for i := 0; i < len(pcm); i += 2 {
			peak := max(math.Abs(float64(pcm[i])), math.Abs(float64(pcm[i+1])))
			j := frame * peakCount / a.frames
			k := frame * bins / a.frames
			overview[j] = max(overview[j], peak/32768)
			detail[k] = max(detail[k], uint16(math.Round(peak*255/32768)))
			frame++
		}
	})
	return overview, detail, err
}
