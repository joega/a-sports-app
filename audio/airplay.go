package main

import (
	"context"
	"encoding/binary"
	"io"
	"slices"
	"time"

	"github.com/gen2brain/malgo"
	"github.com/joega/a-sports-app/audio/internal/airplay"
	"github.com/joega/a-sports-app/audio/internal/relay"
)

type airplayPrepare func(context.Context, relay.Device, func() string) error

// Only the command loop changes the active route. The worker can request
// a PIN without holding the route lock or blocking playback, stop or quit.
type verification struct {
	id                    string
	delayMs               int
	paired, restoreFailed bool
	cancel                context.CancelFunc
	code                  chan string
	done                  chan error
}

func (r *radio) verifyAirplay(id string, restore bool, delayMs int) {
	o := r.routeState()
	o.mu.Lock()
	o.dirty = true
	if o.scanning || o.switching {
		o.mu.Unlock()
		return
	}
	index := slices.IndexFunc(o.airplayDevices, func(d relay.Device) bool { return d.ID == id })
	if index < 0 || !slices.ContainsFunc(o.visible(), func(d outputDevice) bool { return d.ID == id }) {
		o.problem = "AirPlay receiver unavailable. Find AirPlay devices again."
		o.mu.Unlock()
		return
	}
	o.problem = ""
	if id == o.selected && !o.unavailable {
		o.mu.Unlock()
		if o.chooseWithDelay(&id, r.manager != nil, delayMs) {
			r.manager.refresh()
		}
		return
	}
	device := o.airplayDevices[index]
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	v := &verification{id: id, delayMs: delayMs, cancel: cancel, code: make(chan string, 1), done: make(chan error, 1)}
	r.verification = v
	o.scanning = true
	o.mu.Unlock()
	prepare, vault := r.prepareAirplay, r.vault
	go func() {
		if restore {
			v.restoreFailed = vault.Restore(ctx, device) != nil
			if ctx.Err() != nil {
				v.done <- ctx.Err()
				return
			}
		}
		err := prepare(ctx, device, func() string {
			o.mu.Lock()
			if ctx.Err() == nil {
				o.pairing, o.dirty = id, true
			}
			o.mu.Unlock()
			select {
			case pin := <-v.code:
				return pin
			case <-ctx.Done():
				return ""
			}
		})
		if ctx.Err() != nil {
			err = ctx.Err()
		} else if err == nil {
			v.paired = vault.HasCredentials(device)
		}
		v.done <- err
	}()
}

func (r *radio) answerAirplay(c request) {
	o := r.routeState()
	o.mu.Lock()
	defer o.mu.Unlock()
	o.dirty = true
	v := r.verification
	if v == nil || c.OutputID == nil || *c.OutputID != v.id || o.pairing != v.id || c.PIN == nil {
		return
	}
	code := *c.PIN
	if code != "" {
		if len(code) != 4 {
			return
		}
		for _, d := range code {
			if d < '0' || d > '9' {
				return
			}
		}
	}
	o.pairing = ""
	v.code <- code
}

func (r *radio) cancelVerification() {
	if v := r.verification; v != nil {
		v.cancel()
		r.verification = nil
		o := r.routeState()
		o.mu.Lock()
		o.pairing, o.scanning, o.dirty = "", false, true
		o.mu.Unlock()
	}
}

func (r *radio) finishVerification() {
	v := r.verification
	if v == nil {
		return
	}
	select {
	case err := <-v.done:
		r.cancelVerification()
		o := r.routeState()
		if err == nil {
			o.mu.Lock()
			o.pairedID = ""
			if v.paired {
				o.pairedID = v.id
			}
			o.mu.Unlock()
			if o.chooseWithDelay(&v.id, r.manager != nil, v.delayMs) {
				r.manager.refresh()
			}
			if v.restoreFailed {
				o.mu.Lock()
				if o.problem == "" {
					o.problem = airplay.ErrStorage.Error()
				}
				o.mu.Unlock()
			}
			return
		}
		o.mu.Lock()
		defer o.mu.Unlock()
		switch err {
		case context.Canceled:
			o.problem = ""
		case context.DeadlineExceeded:
			o.problem = "AirPlay verification timed out. Select the receiver again."
		default:
			o.problem = airplay.Problem(err)
			if o.problem == "" {
				o.problem = airplay.ErrConnect.Error()
			}
		}
	default:
	}
}

// Feed the live mix at wall-clock speed. Carry the converter's fractional
// position across blocks and write 44.1 kHz network-order stereo to pyatv.
func airplayStream(render malgo.DataProc) relay.Stream {
	return func(ctx context.Context, w io.Writer) error {
		const frames = Rate / 100
		var raw [frames * frameSize]byte
		var samples [frames * 2]int16
		var conv converter
		write := func(pcm []int16) error {
			for i, s := range pcm {
				binary.BigEndian.PutUint16(raw[2*i:], uint16(s))
			}
			_, err := w.Write(raw[:2*len(pcm)])
			return err
		}
		ticker := time.NewTicker(10 * time.Millisecond)
		defer ticker.Stop()
		for {
			select {
			case <-ctx.Done():
				return ctx.Err()
			case <-ticker.C:
				render(raw[:], nil, frames)
				for i := range samples {
					samples[i] = int16(binary.LittleEndian.Uint16(raw[2*i:]))
				}
				if err := conv.convert(write, samples[:], Rate, 44100); err != nil {
					return err
				}
			}
		}
	}
}
