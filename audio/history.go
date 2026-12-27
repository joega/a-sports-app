// Adapted from Yakker d1449db, tools/go-player/engine (licenses/yakker.txt).
// Positions count stereo frames at 48 kHz, independently of the output device.
package main

/*
#cgo LDFLAGS: -lopus -lm
#include <opus.h>
static int configure(OpusEncoder *e, int *delay) {
    int rc = opus_encoder_ctl(e, OPUS_SET_BITRATE(128000));
    if (!rc) rc = opus_encoder_ctl(e, OPUS_SET_VBR(0));
    if (!rc) rc = opus_encoder_ctl(e, OPUS_SET_COMPLEXITY(5));
    if (!rc) rc = opus_encoder_ctl(e, OPUS_GET_LOOKAHEAD(delay));
    return rc;
}
static void reset_decoder(OpusDecoder *d) { opus_decoder_ctl(d, OPUS_RESET_STATE); }
*/
import "C"

import (
	"encoding/binary"
	"errors"
	"fmt"
	"sync"
	"unsafe"
)

const (
	Rate          = 48000
	Seconds       = 30 * 60
	block         = 960 // 20 ms
	preroll       = 6
	recent        = 2 * Rate
	startupFrames = Rate / 4
)

type packet [320]byte

// Reserve indices for the full rewind window, but commit 5.12 seconds
// at a time. Only the producer allocates pages, once per physical slot.
const pageSize = 256

type history struct {
	slots int64
	pages []*packetPage
}

func newHistory(slots int) history {
	return history{int64(slots), make([]*packetPage, (slots+pageSize-1)/pageSize)}
}
func (h *history) at(index int64) *packet {
	i := index % h.slots
	return h.pages[i/pageSize].at(i % pageSize)
}

type stereo [block * 2]int16

type Player struct {
	mu                                     sync.Mutex
	encoder                                *C.OpusEncoder
	pending                                stereo
	filled                                 int
	packets                                history
	disk                                   *diskHistory
	encoded                                packet
	peaks                                  []uint16
	delay, capacity                        int64
	tail                                   [recent * 2]int16
	reader                                 reader
	end, cursor, played                    int64
	syncDelay, syncApplied                 int64
	paused, connected, interrupted, failed bool
	retry                                  chan struct{}
	retryAttempt, retryLimit               int
	floor                                  int64
	volume                                 float64
	title                                  string
	liveOnly, deferred, rebuffering        bool
}

func newHistoryPlayer(seconds int) (*Player, error) {
	if seconds < 1 || seconds > Seconds {
		return nil, errors.New("invalid history duration")
	}
	p := &Player{retry: make(chan struct{}, 1), capacity: int64(seconds) * Rate, volume: 1, packets: newHistory(seconds*50 + preroll + 2)}
	var rc, delay C.int
	p.encoder = C.opus_encoder_create(Rate, 2, C.OPUS_APPLICATION_AUDIO, &rc)
	if rc != 0 {
		return nil, opusError(rc)
	}
	if rc = C.configure(p.encoder, &delay); rc != 0 {
		p.Close()
		return nil, opusError(rc)
	}
	p.delay = int64(delay)
	if err := p.reader.init(); err != nil {
		p.Close()
		return nil, err
	}
	return p, nil
}
func opusError(rc C.int) error { return fmt.Errorf("opus: %s", C.GoString(C.opus_strerror(rc))) }

// Close after the producer and output device have stopped.
func (p *Player) Close() {
	if p.encoder != nil {
		C.opus_encoder_destroy(p.encoder)
		p.encoder = nil
	}
	p.reader.close()
	if d := p.disk; d != nil {
		select {
		case <-d.done:
			return
		default:
		}
		close(d.stop)
		<-d.done
		d.file.Close()
	}
}

// Append has one producer. Publish complete packets and their original PCM
// together so the output callback never waits for the encoder.
func (p *Player) Append(samples []int16) error {
	if len(samples)%2 != 0 {
		return errors.New("incomplete stereo frame")
	}
	for len(samples) > 0 {
		n := copy(p.pending[p.filled:], samples)
		p.filled += n
		samples = samples[n:]
		if p.filled < len(p.pending) {
			break
		}
		p.filled = 0
		p.mu.Lock()
		// Keep a short PCM runway in live-only mode. If input bursts ahead
		// of playback, retain the backlog rather than dropping unheard audio.
		// Once encoding starts, wait for half a second of headroom before
		// dropping the packets. Otherwise jitter at the boundary can force
		// another two seconds of encoding on every other input block.
		limit := int64(recent - preroll*block)
		if !p.deferred {
			limit -= Rate / 2
		}
		if p.liveOnly && !p.paused && p.end+block-p.cursor <= limit {
			if !p.deferred {
				clear(p.packets.pages)
				p.reader.index = -1
				p.deferred = true
			}
			p.floor = max(p.floor, p.end+block-recent+preroll*block)
			p.publishBlock()
			p.mu.Unlock()
			continue
		}
		deferred, end := p.deferred, p.end
		p.mu.Unlock()
		if deferred {
			// Only this producer writes tail. Fill all needed decoder preroll
			// before publishing a frame that would overwrite an older PCM block.
			for pos := max(0, end-recent); pos < end; pos += block {
				if err := p.encodeBlock(pos, p.tail[2*(pos%recent):]); err != nil {
					return err
				}
			}
		}
		if err := p.encodeBlock(end, p.pending[:]); err != nil {
			return err
		}
		p.mu.Lock()
		p.deferred = false
		p.publishBlock()
		p.mu.Unlock()
	}
	return nil
}

func (p *Player) encodeBlock(pos int64, pcm []int16) error {
	pkt := &p.encoded
	rc := C.opus_encode(p.encoder, (*C.opus_int16)(unsafe.Pointer(&pcm[0])), block, (*C.uchar)(&pkt[0]), C.opus_int32(len(pkt)))
	if rc < 0 {
		return opusError(rc)
	}
	if int(rc) != len(pkt) {
		return errors.New("unexpected Opus packet size")
	}
	p.mu.Lock()
	idx := (pos / block) % p.packets.slots
	if p.packets.pages[idx/pageSize] == nil {
		// Only reuse for a full page. Switching out of live-only mode
		// can start mid-page and needs a zeroed prefix.
		if d := p.disk; d != nil && d.spare != nil && idx%pageSize == 0 {
			p.packets.pages[idx/pageSize], d.spare = d.spare, nil
		} else {
			p.packets.pages[idx/pageSize] = new(packetPage)
		}
	}
	*p.packets.at(idx) = *pkt
	data := p.packets.pages[idx/pageSize]
	spill := p.disk != nil && !p.disk.failed && idx%pageSize == pageSize-1
	p.mu.Unlock()
	if spill {
		p.spill(pos/(block*pageSize), data)
	}
	return nil
}
func (p *Player) publishBlock() {
	if p.peaks != nil {
		if p.liveOnly && p.deferred {
			// No timeline is visible. Drop any temporary Pause history.
			p.peaks = []uint16{}
		} else {
			p.restorePeaks()
			p.peaks[(p.end/block)%p.packets.slots] = Peak(p.pending[:])
		}
	}
	copy(p.tail[(p.end%recent)*2:], p.pending[:])
	p.end += block
	p.interrupted = false
	p.cursor = max(p.cursor, p.first())
}

type reader struct {
	dec     *C.OpusDecoder
	pcm     stereo
	index   int64
	minimum int64
}

func (r *reader) init() error {
	var rc C.int
	r.dec = C.opus_decoder_create(Rate, 2, &rc)
	r.index = -1
	if rc != 0 {
		return opusError(rc)
	}
	return nil
}
func (r *reader) close() {
	if r.dec != nil {
		C.opus_decoder_destroy(r.dec)
		r.dec = nil
	}
}

// An Opus packet includes encoder delay. Warm the decoder on earlier packets
// after a seek, even when the requested position is the oldest retained frame.
func (r *reader) read(at func(int64) *packet, position int64) ([]int16, error) {
	index := position / block
	if index != r.index && index != r.index+1 {
		C.reset_decoder(r.dec)
		r.index = max(r.minimum, index-preroll) - 1
	}
	for r.index < index {
		pkt := at(r.index + 1)
		if pkt == nil {
			return nil, errors.New("missing rewind packet")
		}
		rc := C.opus_decode(r.dec, (*C.uchar)(&pkt[0]), C.opus_int32(len(packet{})), (*C.opus_int16)(unsafe.Pointer(&r.pcm[0])), block, 0)
		if rc != block {
			return nil, opusError(rc)
		}
		r.index++
	}
	return r.pcm[position%block*2:], nil
}

func (p *Player) first() int64 { return max(p.floor, p.end-p.capacity) }
func (p *Player) Render(out []byte) {
	clear(out)
	p.mu.Lock()
	defer p.mu.Unlock()
	if p.paused {
		return
	}
	p.trimSyncDelayLocked()
	// Consume silence on the output clock, even when a whole HLS
	// segment has arrived at once. Never count it as played audio.
	if p.syncApplied < p.syncDelay {
		hold := min(int64(len(out)/4), p.syncDelay-p.syncApplied)
		p.syncApplied += hold
		out = out[4*hold:]
		if len(out) < 4 {
			return
		}
	}
	edge := p.end - p.syncDelay
	if p.rebuffering && edge-p.cursor < startupFrames {
		return
	}
	p.rebuffering = false
	for len(out) >= 4 && p.cursor < edge {
		var pcm []int16
		if p.cursor >= p.end-recent {
			pcm = p.tail[p.cursor%recent*2:]
		} else {
			var err error
			if !p.warm() {
				return
			}
			pcm, err = p.reader.read(p.packetAt, p.cursor+p.delay)
			if err != nil {
				return
			}
		}
		n := min(int64(len(pcm)/2), int64(len(out)/4), edge-p.cursor)
		if p.volume != 0 {
			dst := out[:4*n]
			for i, v := range pcm[:2*n] {
				binary.LittleEndian.PutUint16(dst[2*i:], uint16(int16(float64(v)*p.volume)))
			}
		}
		out = out[4*n:]
		p.cursor += n
		p.played += n
	}
	// Only an actual short callback signals starvation. A callback that
	// consumes the last frame exactly may be followed by an on-time block.
	p.rebuffering = len(out) >= 4
}
func (p *Player) Stats() (end, cursor, played int64) {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.end, p.cursor, p.played
}
