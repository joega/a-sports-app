// Adapted from Yakker d1449db, tools/go-player/engine (licenses/yakker.txt).
package main

import (
	"context"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"sync"
)

// Part resolves the managed path immediately before opening, including for
// later parts that may have disappeared since the show was selected.
type Part struct {
	ID     string
	Frames int64
	Path   func() (string, error)
}

type Playhead struct {
	ID                string
	Frame             int64
	Length            int64
	Speed             float64
	Paused, Completed bool
	Growing, Waiting  bool
}

type audioBlock struct {
	pcm                stereo
	id                 string
	start, end, length int64
	n                  int
	err                error
}

type growth struct {
	frames int64
	final  bool
}

type queue struct {
	growth  chan growth
	cancel  context.CancelFunc
	done    chan struct{}
	blocks  chan audioBlock
	current audioBlock
	offset  int
	loop    bool
}

// Deck owns one read-ahead worker. Commands are serialized by the caller.
// Render only consumes prepared blocks and can cross parts mid-callback.
type Deck struct {
	mu        sync.Mutex
	queue     *queue
	head      Playhead
	completed []string
	warnings  []error
}

// Play prepares the initial file before replacing the previous queue.
func (d *Deck) Play(parts []Part, start int64, speed float64, paused bool) error {
	return d.play(parts, start, speed, paused, false)
}

// PlayGrowing takes an independent reader on a recorder-owned file. Frames
// must cover only fully written pages, minus Opus pre-skip. Seeking to the
// exact current edge waits for the next page without replaying samples.
func (d *Deck) PlayGrowing(part Part, start int64, speed float64, paused bool) error {
	if part.ID == "" || part.Frames <= 0 || start < 0 || start > part.Frames {
		return errors.New("invalid growing recording range")
	}
	return d.play([]Part{part}, start, speed, paused, true)
}

// UpdateGrowing publishes the latest committed length, even while paused.
// The worker owns the decoder and can keep the same descriptor across rename.
// Ignore stale notifications for sources that have been replaced.
func (d *Deck) UpdateGrowing(id string, frames int64, final bool) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	h := &d.head
	if !h.Growing || h.ID != id {
		return nil
	}
	if frames < h.Length || frames > maxSavedFrames {
		return errors.New("invalid growing recording length")
	}
	if frames == h.Length && !final {
		return nil
	}
	h.Length, h.Growing = frames, !final
	if final && h.Frame == frames {
		h.Completed, h.Paused = true, true
		d.completed = append(d.completed, id)
	}
	// Coalesce updates when the audio queue is full. The only other
	// participant is a receiver, so this send cannot block.
	updates := d.queue.growth
	select {
	case <-updates:
	default:
	}
	updates <- growth{frames, final}
	return nil
}

func (d *Deck) play(parts []Part, start int64, speed float64, paused, growing bool) error {
	if len(parts) == 0 {
		return errors.New("no playable parts")
	}
	file, tempo, err := prepare(parts[0], start, speed, growing)
	if err != nil {
		return err
	}
	ctx, cancel := context.WithCancel(context.Background())
	q := &queue{cancel: cancel, done: make(chan struct{}), blocks: make(chan audioBlock, 50)}
	if growing {
		q.growth = make(chan growth, 1)
	}
	go q.fill(ctx, parts, file, tempo, speed)
	d.replace(q, Playhead{ID: parts[0].ID, Frame: start, Length: parts[0].Frames, Speed: speed, Paused: paused, Growing: growing})
	return nil
}

// Preview streams a frozen selection with a selection-relative clock. Empty
// IDs keep preview completion out of the library's resume and played state.
func (d *Deck) Preview(a *FrozenAudio, from, to int64, loop bool) error {
	if a == nil || from < 0 || to <= from || to > a.frames {
		return errors.New("invalid preview range")
	}
	ctx, cancel := context.WithCancel(context.Background())
	q := &queue{cancel: cancel, done: make(chan struct{}), blocks: make(chan audioBlock, 50), loop: loop}
	go q.fillPreview(ctx, a, from, to)
	d.replace(q, Playhead{Length: to - from, Speed: 1})
	return nil
}

func (q *queue) fillPreview(ctx context.Context, a *FrozenAudio, from, to int64) {
	defer close(q.done)
	defer close(q.blocks)
	// Stream the first pass as it decodes. Cache at most one frozen selection
	// (120 s) so even a tiny loop near the end never has to decode its preroll
	// again. Pack across wraps to keep the same read-ahead for short loops.
	length := to - from
	var repeat []int16
	if q.loop {
		repeat = make([]int16, 0, length*2)
	}
	b := audioBlock{length: length}
	emit := func(pcm []int16) {
		for len(pcm) > 0 {
			n := copy(b.pcm[b.n*2:], pcm)
			b.n += n / 2
			pcm = pcm[n:]
			if b.n == block || (!q.loop && b.start+int64(b.n) == length) {
				b.end = b.start + int64(b.n)
				select {
				case q.blocks <- b:
				case <-ctx.Done():
					return
				}
				b.start, b.n = b.end%length, 0
			}
		}
	}
	err := a.Walk(ctx, from, to, func(pcm []int16) {
		if q.loop {
			repeat = append(repeat, pcm...)
		}
		emit(pcm)
	})
	if err != nil {
		select {
		case q.blocks <- audioBlock{err: err}:
		case <-ctx.Done():
		}
		return
	}
	for q.loop && ctx.Err() == nil {
		emit(repeat)
	}
}

func (d *Deck) replace(q *queue, head Playhead) {
	d.mu.Lock()
	old := d.queue
	d.queue, d.head = q, head
	d.mu.Unlock()
	old.close()
}

func prepare(part Part, start int64, speed float64, growing bool) (*SavedFile, *Tempo, error) {
	path, err := part.Path()
	if err != nil {
		return nil, nil, err
	}
	file, err := OpenSaved(path, part.Frames)
	if err != nil {
		return nil, nil, err
	}
	tempo, err := newTempo(file, start, part.Frames, speed, growing)
	if err != nil {
		file.Close()
		return nil, nil, err
	}
	return file, tempo, nil
}

func (q *queue) fill(ctx context.Context, parts []Part, file *SavedFile, tempo *Tempo, speed float64) {
	defer close(q.done)
	defer close(q.blocks)
	send := func(b audioBlock) bool {
		select {
		case <-ctx.Done():
			return false
		case q.blocks <- b:
			return true
		}
	}
	updates := q.growth
	for i, p := range parts {
		if i > 0 {
			if ctx.Err() != nil {
				return
			}
			var err error
			file, tempo, err = prepare(p, 0, speed, false)
			if err != nil {
				if !send(audioBlock{err: fmt.Errorf("skipping part %s: %w", p.ID, err)}) {
					return
				}
				continue
			}
		}
		for ctx.Err() == nil {
			b := audioBlock{id: p.ID, start: tempo.Position(), length: p.Frames}
			n, err := tempo.ReadBlock(b.pcm[:])
			if err != nil {
				if err == io.EOF && updates != nil {
					select {
					case <-ctx.Done():
						file.Close()
						return
					case change := <-updates:
						tempo.extend(change.frames)
						if change.final {
							updates = nil
						}
						continue
					}
				}
				if err != io.EOF {
					send(audioBlock{err: fmt.Errorf("reading %s: %w", p.ID, err)})
				}
				break
			}
			b.n, b.end = n, tempo.Position()
			if !send(b) {
				break
			}
		}
		file.Close()
	}
}
func (q *queue) close() {
	if q != nil {
		q.cancel()
		<-q.done
	}
}
func (d *Deck) Close() {
	d.mu.Lock()
	q := d.queue
	d.queue = nil
	d.head = Playhead{}
	d.mu.Unlock()
	q.close()
}
func (d *Deck) Pause(value bool) { d.mu.Lock(); d.head.Paused = value; d.mu.Unlock() }
func (d *Deck) Head() Playhead   { d.mu.Lock(); defer d.mu.Unlock(); return d.playhead() }

func (d *Deck) playhead() Playhead {
	h := d.head
	h.Waiting = h.Growing && !h.Paused && h.Frame == h.Length
	return h
}

// Drain returns only transitions already heard, never events from read-ahead.
func (d *Deck) Drain() (Playhead, []string, []error) {
	d.mu.Lock()
	defer d.mu.Unlock()
	ids, errs := d.completed, d.warnings
	d.completed, d.warnings = nil, nil
	return d.playhead(), ids, errs
}

// Render returns false only when the caller should render live audio.
func (d *Deck) Render(out []byte, volume int) bool {
	d.mu.Lock()
	defer d.mu.Unlock()
	q := d.queue
	if q == nil {
		return false
	}
	clear(out)
	if d.head.Paused {
		return true
	}
	for len(out) >= 4 {
		if q.offset == q.current.n {
			select {
			case b, ok := <-q.blocks:
				if !ok {
					d.head.Paused = true
					return true
				}
				if b.err != nil {
					d.warnings = append(d.warnings, b.err)
					continue
				}
				q.current = b
				q.offset = 0
			default:
				return true
			}
		}
		b := &q.current
		n := min(len(out)/4, b.n-q.offset)
		for i, v := range b.pcm[q.offset*2 : (q.offset+n)*2] {
			binary.LittleEndian.PutUint16(out[i*2:], uint16(int(v)*volume/100))
		}
		q.offset += n
		out = out[n*4:]
		// Growing blocks can predate a later length update or finalization.
		if q.growth == nil {
			d.head.ID, d.head.Length = b.id, b.length
		}
		d.head.Frame = b.start + (b.end-b.start)*int64(q.offset)/int64(b.n)
		if q.loop {
			d.head.Frame %= b.length
		}
		d.head.Completed = !d.head.Growing && d.head.Frame == d.head.Length
		if d.head.Completed && b.id != "" {
			d.completed = append(d.completed, b.id)
		}
	}
	return true
}
