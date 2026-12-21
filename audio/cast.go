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
	"time"
	"unsafe"

	"github.com/gen2brain/malgo"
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
