package main

/*
#include <opusenc.h>
static OggOpusEnc *cast_encoder(int rate, int *err) {
    OggOpusComments *tags = ope_comments_create();
    if (!tags) { *err=OPE_ALLOC_FAIL; return NULL; }
    OggOpusEnc *enc = ope_encoder_create_pull(tags, rate, 2, 0, err);
    ope_comments_destroy(tags);
    if (!enc) return NULL;
    *err = ope_encoder_ctl(enc, OPUS_SET_BITRATE(128000));
    if (!*err) *err = ope_encoder_ctl(enc, OPE_SET_MUXING_DELAY(4800));
    if (!*err) *err = ope_encoder_ctl(enc, OPE_SET_DECISION_DELAY(0));
    if (*err) { ope_encoder_destroy(enc); return NULL; }
    return enc;
}
*/
import "C"

import (
	"context"
	"io"
	"net/http"
	"slices"
	"strings"
	"time"
	"unsafe"

	"github.com/gen2brain/malgo"
	"github.com/joega/a-sports-app/audio/internal/cast"
	"github.com/joega/a-sports-app/audio/internal/relay"
)

// Pull the same post-volume stereo samples as the native device. The
// receiver's buffering never drives the rewind cursor faster than real time.
func castStream(render malgo.DataProc) relay.Stream {
	return func(ctx context.Context, w io.Writer) error {
		var rc C.int
		enc := C.cast_encoder(Rate, &rc)
		if enc == nil {
			return opeError(rc)
		}
		defer C.ope_encoder_destroy(enc)
		const frames = Rate / 50
		var pcm [frames * 2]int16
		raw := unsafe.Slice((*byte)(unsafe.Pointer(&pcm[0])), frames*4)
		tick := time.NewTicker(20 * time.Millisecond)
		defer tick.Stop()
		for {
			select {
			case <-ctx.Done():
				return ctx.Err()
			case <-tick.C:
				render(raw, nil, frames)
				if err := opeError(C.ope_encoder_write(enc, (*C.opus_int16)(unsafe.Pointer(&pcm[0])), frames)); err != nil {
					return err
				}
				if err := writeOpusPages(enc, w); err != nil {
					return err
				}
				if flush, ok := w.(http.Flusher); ok {
					flush.Flush()
				}
			}
		}
	}
}

// Keep addresses inside the helper. A normal device refresh never sends
// multicast packets, and local enumeration cannot erase an active Cast route.
func (o *outputRoutes) visible() []outputDevice {
	out := make([]outputDevice, 0, 32)
	for _, d := range o.receivers {
		out = append(out, outputDevice{d.ID, d.Name})
	}
	return append(out, o.devices[:min(32-len(out), len(o.devices))]...)
}

func (o *outputRoutes) scanCast(discover func() ([]cast.Receiver, error)) {
	o.mu.Lock()
	defer o.mu.Unlock()
	o.dirty = true
	if o.scanning || o.switching {
		return
	}
	if discover == nil {
		o.problem = "Cast is disabled for silent tests."
		return
	}
	o.scanning = true
	go func() {
		devices, err := discover()
		o.mu.Lock()
		defer o.mu.Unlock()
		o.scanning, o.dirty = false, true
		if err != nil {
			o.problem = "Cast discovery unavailable. Check your local network."
			return
		}
		o.receivers = nil
		for _, d := range devices {
			d.Name = cleanOutputName(d.Name)
			if d.Name == "" {
				continue
			}
			o.receivers = append(o.receivers, d)
			if len(o.receivers) == 16 {
				break
			}
		}
		o.problem = ""
		if len(o.receivers) == 0 {
			o.problem = "No Cast devices found. Check that you’re on the same network."
		}
	}()
}

func (o *outputRoutes) receiver(id string) (cast.Receiver, bool) {
	o.mu.Lock()
	defer o.mu.Unlock()
	i := slices.IndexFunc(o.receivers, func(d cast.Receiver) bool { return d.ID == id })
	if i < 0 {
		return cast.Receiver{}, false
	}
	return o.receivers[i], true
}

type castStart func(context.Context, cast.Receiver, relay.Stream, func()) (func(), error)

func (p *player) radioOpener(start castStart) deviceOpen {
	// If another sender takes over or stops playback, never relaunch the
	// receiver behind their back. Wait for a new, explicit output change.
	var lastCast string
	return func(ctx context.Context, cb malgo.DeviceCallbacks) (func(), error) {
		var stop func()
		err := p.routes.open(func(id string) error {
			if ctx.Err() != nil {
				return ctx.Err()
			}
			if !strings.HasPrefix(id, "cast-") {
				lastCast = ""
				stop = p.pause
				return p.openOutput(id, cb)
			}
			p.routes.mu.Lock()
			retry := p.routes.switching
			p.routes.mu.Unlock()
			device, ok := p.routes.receiver(id)
			if !ok || lastCast == id && !retry {
				return cast.ErrUnavailable
			}
			lastCast = id
			var err error
			stop, err = start(ctx, device, castStream(cb.Data), cb.Stop)
			return err
		})
		return stop, err
	}
}
