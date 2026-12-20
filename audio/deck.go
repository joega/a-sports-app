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
}

type audioBlock struct {
	pcm                stereo
	id                 string
	start, end, length int64
	n                  int
	err                error
}

type queue struct {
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
	if len(parts) == 0 {
		return errors.New("no playable parts")
	}
	file, tempo, err := prepare(parts[0], start, speed)
	if err != nil {
		return err
	}
	ctx, cancel := context.WithCancel(context.Background())
	q := &queue{cancel: cancel, done: make(chan struct{}), blocks: make(chan audioBlock, 50)}
	go q.fill(ctx, parts, file, tempo, speed)
	d.replace(q, Playhead{ID: parts[0].ID, Frame: start, Length: parts[0].Frames, Speed: speed, Paused: paused})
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

func prepare(part Part, start int64, speed float64) (*SavedFile, *Tempo, error) {
	path, err := part.Path()
	if err != nil {
		return nil, nil, err
	}
	file, err := OpenSaved(path, part.Frames)
	if err != nil {
		return nil, nil, err
	}
	tempo, err := NewTempo(file, start, part.Frames, speed)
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
	for i, p := range parts {
		if i > 0 {
			if ctx.Err() != nil {
				return
			}
			var err error
			file, tempo, err = prepare(p, 0, speed)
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
func (d *Deck) Head() Playhead   { d.mu.Lock(); defer d.mu.Unlock(); return d.head }

// Drain returns only transitions already heard, never events from read-ahead.
func (d *Deck) Drain() (Playhead, []string, []error) {
	d.mu.Lock()
	defer d.mu.Unlock()
	ids, errs := d.completed, d.warnings
	d.completed, d.warnings = nil, nil
	return d.head, ids, errs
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
		d.head.ID, d.head.Length = b.id, b.length
		d.head.Frame = b.start + (b.end-b.start)*int64(q.offset)/int64(b.n)
		if q.loop {
			d.head.Frame %= b.length
		}
		d.head.Completed = d.head.Frame == b.length
		if d.head.Completed && b.id != "" {
			d.completed = append(d.completed, b.id)
		}
	}
	return true
}
