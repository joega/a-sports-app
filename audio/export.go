// Adapted from Yakker d1449db, tools/go-player/engine (licenses/yakker.txt).
package main

/*
#cgo LDFLAGS: -lopusenc -lopus -lm
#include <opusenc.h>

static OggOpusEnc *clip_encoder(int rate, int *err) {
 OggOpusComments *tags = ope_comments_create();
 if (!tags) { *err=OPE_ALLOC_FAIL; return NULL; }
 OggOpusEnc *enc = ope_encoder_create_pull(tags, rate, 2, 0, err);
 ope_comments_destroy(tags);
 return enc;
}
*/
import "C"

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"unsafe"

	"github.com/joega/a-sports-app/audio/internal/recording"
)

func (a *FrozenAudio) Export(ctx context.Context, path string, from, to int64) error {
	return saveStream(ctx, path, to-from, func(emit func([]int16)) error { return a.Walk(ctx, from, to, emit) })
}
func saveStream(ctx context.Context, path string, frames int64, stream func(func([]int16)) error) error {
	f, err := os.CreateTemp(filepath.Dir(path), ".sports-*.opus")
	if err != nil {
		return err
	}
	// Keep the original handle through encoding. Reopening a temp name via C
	// can lose Windows path information and breaks exclusive creation.
	err = encodeClip(f, stream)
	if err == nil {
		err = f.Sync()
	}
	if err = errors.Join(err, f.Close(), ctx.Err()); err == nil {
		err = verifyClip(ctx, f.Name(), frames)
	}
	if err == nil {
		err = recording.PublishAudio(f.Name(), path)
	}
	if err != nil {
		os.Remove(f.Name())
	}
	return err
}

func encodeClip(f *os.File, stream func(func([]int16)) error) error {
	var rc C.int
	enc := C.clip_encoder(Rate, &rc)
	if enc == nil {
		return opeError(rc)
	}
	defer C.ope_encoder_destroy(enc)
	var writeErr error
	err := stream(func(chunk []int16) {
		if writeErr != nil || len(chunk) == 0 {
			return
		}
		writeErr = opeError(C.ope_encoder_write(enc, (*C.opus_int16)(unsafe.Pointer(&chunk[0])), C.int(len(chunk)/2)))
		if writeErr == nil {
			writeErr = writeOpusPages(enc, f)
		}
	})
	if err != nil || writeErr != nil {
		return errors.Join(err, writeErr)
	}
	if err = opeError(C.ope_encoder_drain(enc)); err != nil {
		return err
	}
	return writeOpusPages(enc, f)
}

// Decode the complete temporary export through the same path used by the
// library. Never publish a clip whose final page or sample count is wrong.
func verifyClip(ctx context.Context, path string, frames int64) error {
	s, err := OpenSaved(path, frames)
	if err != nil {
		return err
	}
	defer s.Close()
	var buf [4096]int16
	for frames > 0 {
		if err := ctx.Err(); err != nil {
			return err
		}
		n, err := s.ReadPCM(buf[:min(frames*2, int64(len(buf)))])
		if err != nil {
			return err
		}
		frames -= int64(n)
	}
	if s.index[len(s.index)-1].granule != s.length+s.skip || s.page[5]&4 == 0 {
		return errPage
	}
	return ctx.Err()
}
