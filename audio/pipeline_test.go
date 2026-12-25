package main

import (
	"bufio"
	"bytes"
	"errors"
	"io"
	"slices"
	"testing"
)

// Replay the bundled station through the live decoder, history and callback.
// Drive output from the producer clock so benchmarking never opens a device.
func BenchmarkLivePipeline(b *testing.B) {
	for _, minutes := range []int{30, 0} {
		name := "Rewind"
		if minutes == 0 {
			name = "LiveOnly"
		}
		b.Run(name, func(b *testing.B) {
			p, err := newHistoryPlayer(Seconds)
			if err != nil {
				b.Fatal(err)
			}
			defer p.Close()
			p.configureRewind(minutes)
			p.EnableWaveform()
			p.volume = .68
			var out [block * 4]byte
			var conv converter
			sink := func(pcm []int16, rate int) error {
				if err := conv.push(p.Append, pcm, rate); err != nil {
					return err
				}
				for p.end-p.cursor >= startupFrames+block {
					p.Render(out[:])
				}
				return nil
			}
			b.ReportAllocs()
			for b.Loop() {
				if err := decode(bufio.NewReaderSize(bytes.NewReader(fixture), 32768), sink); !errors.Is(err, io.EOF) {
					b.Fatal(err)
				}
			}
			b.ReportMetric(float64(b.Elapsed().Nanoseconds())*Rate/float64(p.end)/1e6, "ms/audio-sec")
		})
	}
}

// Compute each output position from its absolute frame number, independently
// of the streaming converter's running phase and decoder chunk boundaries.
func TestConverterExactStereo(t *testing.T) {
	var pcm [4096]int16
	for i := range pcm {
		pcm[i] = int16(32767 - i*32857)
	}
	for _, rates := range [][2]int{{8000, Rate}, {32000, Rate}, {44100, Rate}, {96000, Rate}, {192000, Rate}, {Rate, 44100}} {
		rate, target := rates[0], rates[1]
		var c converter
		var got []int16
		write := func(samples []int16) error {
			got = append(got, samples...)
			return nil
		}
		for i := 0; i < len(pcm); i += 74 {
			if err := c.convert(write, pcm[i:min(i+74, len(pcm))], rate, target); err != nil {
				t.Fatal(err)
			}
		}
		var want []int16
		for pos := 0; pos <= (len(pcm)/2-1)*target; pos += rate {
			at, rem := 2*(pos/target), pos%target
			for ch := range 2 {
				a := int64(pcm[at+ch])
				b := int64(pcm[min(at+2+ch, len(pcm)-1)])
				want = append(want, int16(a+(b-a)*int64(rem)/int64(target)))
			}
		}
		if !slices.Equal(got, want) {
			t.Fatalf("%d to %d Hz changed stereo PCM (%d vs %d samples)", rate, target, len(got), len(want))
		}
	}
}
