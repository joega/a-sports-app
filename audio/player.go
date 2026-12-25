package main

import (
	"bytes"
	_ "embed"
	"encoding/binary"
	"errors"
	"io"
	"math"
	"runtime"
	"sync"

	"github.com/gen2brain/malgo"
	"github.com/hajimehoshi/go-mp3"
)

//go:embed ballpark.mp3
var fixture []byte

// go-mp3 always supplies stereo, signed 16-bit, little endian audio.
// The entire local fixture fits in 8 MiB. This is intentionally separate
// from the streaming and rewind implementation for live radio.
const (
	frameSize = 4
	peakCount = 192
)

type player struct {
	pcm   []byte
	rate  int
	peaks []float64

	// Only position and volume are shared with the audio callback. Never
	// hold this lock while waiting on a driver or writing to the pipe.
	mu     sync.Mutex
	frame  int
	volume float64

	routes   outputRoutes
	backends []malgo.Backend
	context  *malgo.AllocatedContext
	device   *malgo.Device
}

func newOutput(silent bool) (*player, error) {
	p := &player{volume: 0.68}
	if silent {
		// malgo v0.11.24's Go enum skips the C ma_backend_custom entry
		// immediately before ma_backend_null. Never pass an empty list,
		// which would let the library auto-select a real output in tests.
		p.backends = []malgo.Backend{nullBackend}
	} else {
		switch runtime.GOOS {
		case "linux":
			p.backends = []malgo.Backend{malgo.BackendPulseaudio, malgo.BackendAlsa}
		case "windows":
			p.backends = []malgo.Backend{malgo.BackendWasapi, malgo.BackendDsound, malgo.BackendWinmm}
		case "darwin":
			p.backends = []malgo.Backend{malgo.BackendCoreaudio}
		default:
			return nil, errors.New("unsupported audio platform")
		}
	}
	return p, nil
}

func newPlayer(silent bool) (*player, error) {
	p, err := newOutput(silent)
	if err != nil {
		return nil, err
	}
	d, err := mp3.NewDecoder(bytes.NewReader(fixture))
	if err != nil {
		return nil, err
	}
	p.rate = d.SampleRate()
	// A seekable embedded MP3 has a known decoded length. Allocate once,
	// so startup never needs a succession of growing PCM copies.
	length := d.Length()
	if p.rate <= 0 || length < frameSize*peakCount || length > 8<<20 || length%frameSize != 0 {
		return nil, errors.New("invalid embedded audio")
	}
	p.pcm = make([]byte, length)
	if _, err = io.ReadFull(d, p.pcm); err != nil {
		return nil, err
	}
	p.peaks = make([]float64, peakCount)
	for i := 0; i < len(p.pcm); i += 2 {
		sample := math.Abs(float64(int16(binary.LittleEndian.Uint16(p.pcm[i:]))))
		bin := i * peakCount / len(p.pcm)
		p.peaks[bin] = max(p.peaks[bin], sample/32768)
	}
	return p, nil
}

func (p *player) durationMs() int { return len(p.pcm) / frameSize * 1000 / p.rate }

func (p *player) render(out, _ []byte, _ uint32) {
	p.mu.Lock()
	defer p.mu.Unlock()
	offset := p.frame * frameSize
	for i := 0; i < len(out); i += 2 {
		v := int16(binary.LittleEndian.Uint16(p.pcm[offset:]))
		binary.LittleEndian.PutUint16(out[i:], uint16(int16(float64(v)*p.volume)))
		offset += 2
		if offset == len(p.pcm) {
			offset = 0
		}
	}
	p.frame = offset / frameSize
}

func (p *player) openCallbacks(cb malgo.DeviceCallbacks) error {
	if p.device != nil && p.device.IsStarted() {
		return nil
	}
	return p.openOutput("", cb)
}

func (p *player) openOutput(id string, cb malgo.DeviceCallbacks) error {
	ctx, backend, err := p.outputContext()
	if err != nil {
		return err
	}
	var native *malgo.DeviceID
	if id != "" {
		_, native, err = discoverOutputs(ctx, backend, id)
		if err != nil || native == nil {
			freeOutputContext(ctx)
			return errors.New("selected audio output unavailable")
		}
	}
	p.pause()
	p.context = ctx
	config := malgo.DefaultDeviceConfig(malgo.Playback)
	config.Playback.Format = malgo.FormatS16
	config.Playback.Channels = 2
	config.SampleRate = uint32(p.rate)
	// Request one 20 ms timeline block per callback instead of two
	// 10 ms Go callbacks. Two periods keep the requested device queue
	// to 40 ms. Drivers may choose a different size, which Render accepts.
	if p.rate == Rate {
		config.PeriodSizeInFrames = block
		config.Periods = 2
	}
	p.device, err = initPlayback(ctx.Context, config, native, cb)
	if err != nil || p.device.Start() != nil {
		p.pause()
		return errors.New("could not start audio device")
	}
	return nil
}

func (p *player) pause() {
	if p.device != nil {
		// Wake the Pulse main loop before joining its worker if the server vanished.
		_ = p.device.Stop()
		p.device.Uninit()
		p.device = nil
	}
	if p.context != nil {
		freeOutputContext(p.context)
		p.context = nil
	}
}

func (p *player) seek(ms int) {
	p.mu.Lock()
	p.frame = min(ms*p.rate/1000, len(p.pcm)/frameSize-1)
	p.mu.Unlock()
}
