// Adapted from Yakker d1449db, tools/go-player/engine (licenses/yakker.txt).
package main

/*
#include <opusenc.h>
static int configure_recording(OggOpusEnc *e) {
 int rc = ope_encoder_ctl(e, OPUS_SET_BITRATE(24000));
 if (!rc) rc = ope_encoder_ctl(e, OPE_SET_MUXING_DELAY(9600));
 if (!rc) rc = ope_encoder_ctl(e, OPE_SET_DECISION_DELAY(0));
 return rc;
}
*/
import "C"

import (
	"context"
	"crypto/sha256"
	"encoding/binary"
	"encoding/hex"
	"errors"
	"hash"
	"io"
	"os"
	"sync"
	"sync/atomic"
	"time"
	"unsafe"

	"github.com/joega/a-sports-app/audio/internal/recording"
)

// Recorder jobs run independently of playback, including when there is no
// output device. The shared manager owns scheduling and linked part retries.
type Recorder struct {
	mu     sync.Mutex
	active map[*capture]struct{}
}

type capture struct {
	prefix   *opusPrefix
	ctx      context.Context
	timer    *time.Timer
	end      time.Time
	window   *captureWindow
	cancel   context.CancelFunc
	done     chan recording.CaptureResult
	finished chan struct{}
}

func (j *capture) Stop()                                { j.cancel(); <-j.finished }
func (j *capture) Done() <-chan recording.CaptureResult { return j.done }

// Stop the old timer before moving the sample budget. Once its callback has
// started we cannot revive this stream; the recorder will reap it normally.
func (j *capture) SetEnd(end time.Time) bool {
	j.window.mu.Lock()
	defer j.window.mu.Unlock()
	if j.ctx.Err() != nil || !j.timer.Stop() {
		return false
	}
	j.window.limit += int64(end.Sub(j.end).Seconds() * Rate)
	j.end = end
	j.timer.Reset(time.Until(end))
	return true
}

// NetworkChanged closes stale readers. The scheduler keeps each playable
// part and retries inside the original capture window.
func (r *Recorder) NetworkChanged() {
	r.mu.Lock()
	defer r.mu.Unlock()
	for j := range r.active {
		j.cancel()
	}
}

func (r *Recorder) Start(parent context.Context, o recording.CaptureOptions) (recording.CaptureJob, error) {
	if err := parent.Err(); err != nil {
		return nil, err
	}
	if !o.End.After(time.Now()) {
		return nil, errors.New("recording end has passed")
	}
	w, err := newOpusWriter(o.Path)
	if err != nil {
		return nil, err
	}
	window := captureWindow{limit: int64(time.Until(o.End).Seconds() * Rate), write: w.write}
	ctx, cancel := context.WithCancel(parent)
	j := &capture{prefix: &w.prefix, ctx: ctx, cancel: cancel, done: make(chan recording.CaptureResult, 1), finished: make(chan struct{}), window: &window, end: o.End, timer: time.AfterFunc(time.Until(o.End), cancel)}
	r.mu.Lock()
	if r.active == nil {
		r.active = make(map[*capture]struct{})
	}
	r.active[j] = struct{}{}
	r.mu.Unlock()
	go func() {
		defer close(j.finished)
		defer close(j.done)
		defer cancel()
		var h playlistCursor
		var conv converter
		var started time.Time
		watchdog := time.AfterFunc(25*time.Second, cancel)
		err := h.receive(ctx, o.URL, func(samples []int16, rate int) error {
			if err := ctx.Err(); err != nil {
				return err
			}
			if started.IsZero() {
				started = time.Now()
			}
			watchdog.Reset(25 * time.Second)
			return conv.push(window.push, samples, rate)
		})
		watchdog.Stop()
		// Finalization can take time. Retire the deadline before draining
		// so a late extension cannot report success on a dead stream.
		window.mu.Lock()
		j.timer.Stop()
		window.mu.Unlock()
		ended := time.Now()
		if ctx.Err() != nil {
			err = nil
		} // lifecycle reason and early exits are handled by Manager
		r.mu.Lock()
		delete(r.active, j)
		r.mu.Unlock()
		if w.err == nil {
			err = errors.Join(err, window.flush())
		}
		result := w.finish()
		result.StartedAt, result.EndedAt = started, ended
		result.Err = errors.Join(result.Err, err)
		j.done <- result
	}()
	return j, nil
}

// Pull complete pages out of libopusenc so the exclusive file descriptor
// never has to be reopened by name and a crash loses only buffered audio.
type opusWriter struct {
	prefix  opusPrefix
	enc     *C.OggOpusEnc
	file    *os.File
	digest  hash.Hash
	pages   io.Writer
	mono    []int16
	samples int64
	err     error
}

func opeError(code C.int) error {
	if code == 0 {
		return nil
	}
	return errors.New(C.GoString(C.ope_strerror(code)))
}
func newOpusWriter(path string) (*opusWriter, error) {
	tags := C.ope_comments_create()
	if tags == nil {
		return nil, errors.New("cannot allocate recording tags")
	}
	defer C.ope_comments_destroy(tags)
	var rc C.int
	enc := C.ope_encoder_create_pull(tags, Rate, 1, 0, &rc)
	if enc == nil {
		return nil, opeError(rc)
	}
	if err := opeError(C.configure_recording(enc)); err != nil {
		C.ope_encoder_destroy(enc)
		return nil, err
	}
	f, err := os.OpenFile(path, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0600)
	if err != nil {
		C.ope_encoder_destroy(enc)
		return nil, err
	}
	digest := sha256.New()
	w := &opusWriter{enc: enc, file: f, digest: digest}
	// A failed identity check disables following this capture only.
	w.prefix.file, _ = f.Stat()
	w.pages = io.MultiWriter(f, digest, &w.prefix)
	return w, nil
}

// opusPrefix is the last writer in the page fanout. Only whole, successfully
// written pages advance the readable boundary. Encoder input can be ahead of
// this by several packets and includes neither the page granule nor pre-skip.
type opusPrefix struct {
	file      os.FileInfo
	skip      int64
	bytes     int64
	published atomic.Pointer[opusBoundary]
}
type opusBoundary struct{ bytes, frames int64 }

func (p *opusPrefix) Write(page []byte) (int, error) {
	p.bytes += int64(len(page))
	le := binary.LittleEndian
	switch le.Uint32(page[18:]) {
	case 0:
		header := 27 + int(page[26])
		p.skip = int64(le.Uint16(page[header+10:]))
	case 1: // OpusTags
	default:
		if frames := int64(le.Uint64(page[6:])) - p.skip; frames > 0 {
			p.published.Store(&opusBoundary{p.bytes, frames})
		}
	}
	return len(page), nil
}

func (j *capture) GrowingFrames(info os.FileInfo) int64 {
	prefix := j.prefix
	if prefix.file != nil && os.SameFile(prefix.file, info) {
		if b := prefix.published.Load(); b != nil && info.Size() >= b.bytes {
			return b.frames
		}
	}
	return 0
}

func writeOpusPages(enc *C.OggOpusEnc, f io.Writer) error {
	var data *C.uchar
	var n C.opus_int32
	for {
		if rc := C.ope_encoder_get_page(enc, &data, &n, 0); rc <= 0 {
			return opeError(rc)
		}
		if _, err := f.Write(unsafe.Slice((*byte)(unsafe.Pointer(data)), int(n))); err != nil {
			return err
		}
	}
}
func (w *opusWriter) write(stereo []int16) error {
	if len(stereo) == 0 {
		return nil
	}
	w.mono = w.mono[:0]
	for i := 0; i < len(stereo); i += 2 {
		w.mono = append(w.mono, int16((int(stereo[i])+int(stereo[i+1]))/2))
	}
	w.err = opeError(C.ope_encoder_write(w.enc, (*C.opus_int16)(unsafe.Pointer(&w.mono[0])), C.int(len(w.mono))))
	if w.err == nil {
		w.samples += int64(len(w.mono))
		w.err = writeOpusPages(w.enc, w.pages)
	}
	return w.err
}
func (w *opusWriter) finish() recording.CaptureResult {
	defer C.ope_encoder_destroy(w.enc)
	if w.samples == 0 {
		// A connection can fail before the first decoded sample. Discard
		// only our own empty placeholder, never a replacement or any audio.
		owned, statErr := w.file.Stat()
		err := errors.Join(w.err, statErr, w.file.Close())
		path := w.file.Name()
		if current, e := os.Lstat(path); e == nil && statErr == nil && current.Size() == 0 && os.SameFile(owned, current) {
			err = errors.Join(err, os.Remove(path))
		}
		return recording.CaptureResult{Err: err}
	}
	if w.err == nil {
		w.err = opeError(C.ope_encoder_drain(w.enc))
		if w.err == nil {
			w.err = writeOpusPages(w.enc, w.pages)
		}
	}
	err := errors.Join(w.err, w.file.Sync(), w.file.Close())
	if err != nil {
		ctx, cancel := context.WithTimeout(context.Background(), 12*time.Second)
		defer cancel()
		result, probeErr := probeOpus(ctx, w.file.Name())
		result.Err = errors.Join(err, probeErr)
		return result
	}
	info, err := os.Stat(w.file.Name())
	if err != nil {
		return recording.CaptureResult{Err: err}
	}
	return recording.CaptureResult{
		Bytes: info.Size(), DurationSeconds: float64(w.samples) / Rate,
		AudioSHA256: hex.EncodeToString(w.digest.Sum(nil)),
	}
}

// Some live servers immediately send many seconds of older audio. Retain
// the newest second during the first second of decoding, then stream to
// disk normally. The absolute sample budget also bounds later HLS bursts.
type captureWindow struct {
	mu        sync.Mutex
	write     func([]int16) error
	limit     int64
	first     time.Time
	pending   []int16
	offset    int
	streaming bool
}

func (w *captureWindow) push(pcm []int16) error {
	if w.first.IsZero() {
		w.first = time.Now()
	}
	if !w.streaming && time.Since(w.first) < time.Second {
		if w.pending == nil {
			w.pending = make([]int16, 0, 2*Rate)
		}
		n := min(len(pcm), cap(w.pending)-len(w.pending))
		w.pending = append(w.pending, pcm[:n]...)
		for pcm = pcm[n:]; len(pcm) > 0; {
			n = copy(w.pending[w.offset:], pcm)
			w.offset = (w.offset + n) % len(w.pending)
			pcm = pcm[n:]
		}
		return nil
	}
	if !w.streaming {
		if err := w.flush(); err != nil {
			return err
		}
	}
	return w.emit(pcm)
}
func (w *captureWindow) flush() error {
	if w.streaming {
		return nil
	}
	w.streaming = true
	pending := w.pending
	w.pending = nil
	if err := w.emit(pending[w.offset:]); err != nil {
		return err
	}
	return w.emit(pending[:w.offset])
}
func (w *captureWindow) emit(samples []int16) error {
	w.mu.Lock()
	frames := min(int64(len(samples)/2), w.limit)
	if frames > 0 {
		w.limit -= frames
	}
	w.mu.Unlock()
	if frames <= 0 {
		return nil
	}
	return w.write(samples[:frames*2])
}
