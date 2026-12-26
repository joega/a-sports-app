package main

// #include "mp3.h"
import "C"
import (
	"bufio"
	"errors"
	"fmt"
	"io"
	"unsafe"

	"github.com/gen2brain/aac"
	_ "github.com/gen2brain/malgo" // links miniaudio, including dr_mp3
)

type sampleSink func(pcm []int16, rate int) error // interleaved stereo

func skipID3(r *bufio.Reader) error {
	for {
		prefix, err := r.Peek(3)
		if err != nil {
			return err
		}
		if string(prefix) != "ID3" {
			return nil
		}
		h, err := r.Peek(10)
		if err != nil {
			return err
		}
		size := 0
		for _, b := range h[6:10] {
			if b >= 128 {
				return errors.New("invalid ID3 length")
			}
			size = size*128 + int(b)
		}
		if size > 4<<20 {
			return errors.New("oversized ID3 tag")
		}
		if h[3] == 4 && h[5]&16 != 0 {
			size += 10
		}
		if _, err = io.CopyN(io.Discard, r, int64(size+10)); err != nil {
			return err
		}
	}
}

func decode(r *bufio.Reader, sink sampleSink) error {
	if err := skipID3(r); err != nil {
		return err
	}
	b, err := r.Peek(7)
	if err != nil {
		return err
	}
	if adtsLength(b) != 0 {
		return decodeAAC(r, sink)
	}
	// A direct relay may join mid-frame. Search within the MP3 decoder's
	// normal lookahead without consuming any MP3 bytes. Require a second
	// header at the declared frame boundary to reject incidental sync words.
	probe, _ := r.Peek(mp3Lookahead)
	for i, limit := 1, len(probe); i+7 <= limit; i++ {
		n := adtsLength(probe[i:])
		if n == 0 {
			continue
		}
		next := i + n
		probe, _ = r.Peek(max(len(probe), next+7))
		if next+7 <= len(probe) && adtsLength(probe[next:]) != 0 {
			r.Discard(i)
			return decodeAAC(r, sink)
		}
	}
	return decodeMP3(r, sink)
}

const mp3Lookahead = 2048

// After synchronization dr_mp3 only needs this frame and the next header.
// Waiting for 2 KiB on every frame adds ~180 ms at 80 kb/s. Keep the full
// search window for free format, bitrate changes and resynchronization.
func peekMP3(r *bufio.Reader, frameBytes int, dec *C.ma_dr_mp3dec) ([]byte, error) {
	if frameBytes == 0 {
		return r.Peek(mp3Lookahead)
	}
	header := dec.header
	matches := func(h []byte) bool {
		// Same sync, version, layer, protection, bitrate and sample rate.
		return h[0] == 0xff && h[1] == byte(header[1]) && h[2]&0xfc == byte(header[2])&0xfc
	}
	head, err := r.Peek(4)
	if err != nil {
		return head, err
	}
	// A new tagged segment is independent of the previous bit reservoir.
	// Only check for ID3 at a synchronized frame boundary. Keep the old
	// header as a size hint if the next segment uses the same format.
	if string(head[:3]) == "ID3" {
		if err := skipID3(r); err != nil {
			return nil, err
		}
		C.ma_dr_mp3dec_init(dec)
		head, err = r.Peek(4)
		if err != nil {
			return head, err
		}
	}
	if matches(head) {
		n := frameBytes + int(head[2]>>1&1) // Layer III padding byte
		pair, err := r.Peek(n + 4)
		if err != nil || matches(pair[n:]) {
			return pair, err
		}
		// dr_mp3 rejects a complete frame followed by a non-audio header.
		// Present just the last frame and leave the tag for the next read.
		if string(pair[n:n+3]) == "ID3" {
			return pair[:n], nil
		}
	}
	return r.Peek(mp3Lookahead)
}

func decodeMP3(r *bufio.Reader, sink sampleSink) error {
	r = bufio.NewReaderSize(r, mp3Lookahead)
	var dec C.ma_dr_mp3dec
	var info C.ma_dr_mp3dec_frame_info
	var pcm [C.MA_DR_MP3_MAX_SAMPLES_PER_FRAME]int16
	// Pass a pointer to cgo's void* argument. Converting &pcm[0] inline
	// makes the generated pointer check box a copy of the entire array
	// on each frame. dr_mp3 writes synchronously into this same buffer.
	output := unsafe.Pointer(&pcm[0])
	C.ma_dr_mp3dec_init(&dec)
	skipped := 0
	var frameBytes int
	for {
		data, err := peekMP3(r, frameBytes, &dec)
		if len(data) < 4 {
			return err
		}
		frames := int(C.ma_dr_mp3dec_decode_frame(&dec, (*C.uint8_t)(&data[0]), C.int(len(data)), output, &info))
		used := int(info.frame_bytes)
		if used <= 0 || used > len(data) {
			return errors.New("invalid MP3 frame length")
		}
		frameBytes = 0
		if frames == 0 {
			// A failed search may include the beginning of a valid frame.
			// Keep enough overlap to decode it on the next read.
			if used == len(data) && err == nil {
				used = 512
			}
			skipped += used
			if skipped > 32768 {
				return errors.New("lost MP3 synchronization")
			}
			r.Discard(used)
			continue
		}
		r.Discard(used)
		skipped = 0
		if info.layer != 3 || (info.channels != 1 && info.channels != 2) || frames > len(pcm)/2 {
			return errors.New("unsupported MP3 frame")
		}
		if dec.header[2]>>4 != 0 {
			// Samples per frame × bytes per second / samples per second.
			frameBytes = frames * int(info.bitrate_kbps) * 125 / int(info.sample_rate)
		}
		if info.channels == 1 {
			for i := frames - 1; i >= 0; i-- {
				pcm[2*i], pcm[2*i+1] = pcm[i], pcm[i]
			}
		}
		if e := sink(pcm[:2*frames], int(info.sample_rate)); e != nil {
			return e
		}
	}
}

func adtsLength(head []byte) int {
	if head[0] != 255 || head[1]&0xf6 != 0xf0 || head[2]>>2&15 >= 13 {
		return 0
	}
	n := int(head[3]&3)<<11 | int(head[4])<<3 | int(head[5]>>5)
	if n <= 7 {
		return 0
	}
	return n
}

func decodeAAC(r *bufio.Reader, sink sampleSink) error {
	var dec *aac.Decoder
	var skipped, failed int
	var samples []float32
	pcm := make([]int16, 0, 8192)
	for {
		if err := skipID3(r); err != nil {
			return err
		}
		head, err := r.Peek(7)
		if err != nil {
			return err
		}
		n := adtsLength(head)
		if n == 0 {
			if skipped >= 32768 {
				return errors.New("lost ADTS synchronization")
			}
			r.Discard(1)
			skipped++
			continue
		}
		frame, err := r.Peek(n)
		if err != nil {
			return err
		}
		if dec == nil {
			h, e := aac.ParseADTS(frame)
			err = e
			if err == nil {
				dec, err = aac.NewDecoder(h.Config)
			}
		}
		if err == nil {
			samples, err = dec.DecodeADTS(samples[:0], frame)
		}
		if err != nil {
			// Seek the next sync word instead of trusting a damaged length.
			dec = nil
			failed++
			if failed >= 8 {
				return fmt.Errorf("repeated AAC decode errors: %w", err)
			}
			r.Discard(1)
			continue
		}
		r.Discard(n)
		failed, skipped = 0, 0
		if len(samples) == 0 {
			continue
		}
		cfg := dec.Config()
		rate := cfg.SampleRate
		if cfg.SBR && cfg.ExtSampleRate > 0 {
			rate = cfg.ExtSampleRate
		}
		if cfg.Channels != 1 && cfg.Channels != 2 {
			return fmt.Errorf("unsupported channel count %d", cfg.Channels)
		}
		pcm = pcm[:0]
		for _, f := range samples {
			v := int16(min(32767, max(-32768, int(f*32768))))
			pcm = append(pcm, v)
			if cfg.Channels == 1 {
				pcm = append(pcm, v)
			}
		}
		if err := sink(pcm, rate); err != nil {
			return err
		}
	}
}
