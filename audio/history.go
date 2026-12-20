// Adapted from Yakker d1449db, tools/go-player/engine (licenses/yakker.txt).
// Keep decoded 20 ms packets so rewind needs no native Opus installation.
package main

import (
	"encoding/binary"
	"errors"
	"sync"
)

const (
	Rate     = 48000
	block    = Rate / 50
	recent   = 2 * Rate
	pageSize = 32 // 640 ms, 120 KiB
)

type packet [block * 2]int16
type history struct {
	slots int64
	pages []*packetPage
}

func newHistory(slots int) history {
	return history{int64(slots), make([]*packetPage, (slots+pageSize-1)/pageSize)}
}
func (h *history) at(index int64) *packet {
	i := index % h.slots
	return &h.pages[i/pageSize][i%pageSize]
}

// Player has a single network producer, a disk reader and an audio consumer.
// All positions are absolute stereo frames until converted for the UI.
type Player struct {
	mu                                     sync.Mutex
	pending                                packet
	filled                                 int
	packets                                history
	disk                                   *diskHistory
	peaks                                  []uint16
	capacity                               int64
	tail                                   [recent * 2]int16
	end, cursor, played, floor             int64
	paused, connected, interrupted, failed bool
	volume                                 float64
}

func newHistoryPlayer(seconds int) *Player {
	return &Player{capacity: int64(seconds) * Rate, volume: 1, packets: newHistory(seconds * 50)}
}

func (p *Player) Close() {
	if d := p.disk; d != nil {
		close(d.stop)
		<-d.done
		d.file.Close()
	}
}

// Only the producer touches pending. Publish complete packets atomically,
// then write full pages to disk outside the audio callback's lock.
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
		peak := Peak(p.pending[:])
		p.mu.Lock()
		idx := (p.end / block) % p.packets.slots
		if p.packets.pages[idx/pageSize] == nil {
			p.packets.pages[idx/pageSize] = new(packetPage)
		}
		*p.packets.at(idx) = p.pending
		if p.peaks != nil {
			p.peaks[idx] = peak
		}
		data := p.packets.pages[idx/pageSize]
		spill := p.disk != nil && !p.disk.failed && idx%pageSize == pageSize-1
		number := p.end / (block * pageSize)
		copy(p.tail[(p.end%recent)*2:], p.pending[:])
		p.end += block
		p.interrupted = false
		p.cursor = max(p.cursor, p.first())
		p.mu.Unlock()
		if spill {
			p.spill(number, data)
		}
	}
	return nil
}

func (p *Player) first() int64 { return max(p.floor, p.end-p.capacity) }

func (p *Player) Render(out []byte) {
	clear(out)
	p.mu.Lock()
	defer p.mu.Unlock()
	if p.paused {
		return
	}
	for len(out) >= 4 && p.cursor < p.end {
		var pcm []int16
		if p.cursor >= p.end-recent {
			pcm = p.tail[p.cursor%recent*2:]
		} else {
			if !p.warm() {
				return
			}
			pcm = p.packetAt(p.cursor / block)[p.cursor%block*2:]
		}
		n := min(int64(len(pcm)/2), int64(len(out)/4), p.end-p.cursor)
		if p.volume != 0 {
			for i, v := range pcm[:2*n] {
				binary.LittleEndian.PutUint16(out[2*i:], uint16(int16(float64(v)*p.volume)))
			}
		}
		out = out[4*n:]
		p.cursor += n
		p.played += n
	}
}
func (p *Player) Stats() (end, cursor, played int64) {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.end, p.cursor, p.played
}
