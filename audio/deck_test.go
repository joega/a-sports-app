// Adapted from Yakker d1449db, tools/go-player/engine (licenses/yakker.txt).
package main

import (
	"bytes"
	"errors"
	"path/filepath"
	"slices"
	"testing"
	"time"
)

func TestDeckTransitionsAndCompletion(t *testing.T) {
	const length = Rate/5 + 33
	path := savedTone(t, length, false)
	good := func() (string, error) { return path, nil }
	missing := func() (string, error) { return "", errors.New("removed") }
	parts := []Part{{"first", length, good}, {"gone", length, missing}, {"last", length, good}}
	for _, speed := range []float64{1, 1.5} {
		var d Deck
		if err := d.Play(parts, 0, speed, true); err != nil {
			t.Fatal(err)
		}
		defer d.Close()
		select {
		case <-d.queue.done:
		case <-time.After(time.Second):
			t.Fatal("queue did not fill")
		}
		out := make([]byte, 4*(2*length+100))
		d.Render(out, 100)
		if !bytes.Equal(out, make([]byte, len(out))) || d.Head().Frame != 0 {
			t.Fatal("pause advanced")
		}
		d.Pause(false)
		size := int(float64(length)/speed + .5)
		d.Render(out[:4*(size+31)], 100)
		h, ids, warnings := d.Drain()
		if !slices.Equal(ids, []string{"first"}) || len(warnings) != 1 || h.ID != "last" || h.Speed != speed || h.Frame == 0 {
			t.Fatal(h, ids, warnings)
		}
		if bytes.Equal(out[size*4:(size+31)*4], make([]byte, 31*4)) {
			t.Fatal("silence at part transition")
		}
		d.Render(out[4*(size+31):], 100)
		h, ids, _ = d.Drain()
		if !h.Completed || !h.Paused || !slices.Equal(ids, []string{"last"}) {
			t.Fatal(h, ids)
		}
		if !bytes.Equal(out[:size*4], out[size*4:2*size*4]) {
			t.Fatal("duplicated or dropped samples at boundary")
		}
	}
}

func TestDeckRapidReplacement(t *testing.T) {
	path := savedTone(t, Rate*2, false)
	parts := []Part{{"test", Rate * 2, func() (string, error) { return path, nil }}}
	var d Deck
	done := make(chan struct{})
	go func() {
		defer close(done)
		buf := make([]byte, 1024)
		for range 500 {
			d.Render(buf, 50)
			time.Sleep(time.Microsecond)
		}
	}()
	for i := range 12 {
		if err := d.Play(parts, int64(i*451), 1.25, false); err != nil {
			t.Fatal(err)
		}
		d.Pause(true)
		d.Drain()
	}
	d.Close()
	<-done
}

func TestPreviewExactRangeAndExport(t *testing.T) {
	p := newTestPlayer(t, 8)
	if err := p.UseDiskHistory(t.TempDir()); err != nil {
		t.Fatal(err)
	}
	feed(t, p, 8)
	// Span a spilled page, a resident page and the PCM tail.
	a, err := p.Freeze(Rate, 8*Rate)
	if err != nil {
		t.Fatal(err)
	}
	feed(t, p, 9)
	const from, to = 5*Rate - 1217, 5*Rate + 2311
	want, err := a.Samples(t.Context(), from, to)
	if err != nil {
		t.Fatal(err)
	}
	var d Deck
	defer d.Close()
	if err := d.Preview(a, 0, a.Frames(), false); err != nil {
		t.Fatal(err)
	}
	if err := d.Preview(a, from, to, false); err != nil {
		t.Fatal(err)
	}
	select {
	case <-d.queue.done:
	case <-time.After(2 * time.Second):
		t.Fatal("preview stalled")
	}
	out := make([]byte, 4*(to-from+1))
	d.Render(out, 100)
	head, ids, warnings := d.Drain()
	if !head.Completed || !head.Paused || head.Frame != to-from || len(ids) != 0 || len(warnings) != 0 {
		t.Fatal(head, ids, warnings)
	}
	for i, v := range want {
		if int16(le.Uint16(out[2*i:])) != v {
			t.Fatalf("preview shifted at sample %d", i)
		}
	}
	path := filepath.Join(t.TempDir(), "rewind.opus")
	if err := a.Export(t.Context(), path, from, to); err != nil {
		t.Fatal(err)
	}
	s, err := OpenSaved(path, to-from)
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	if n, err := s.ReadPCM(want); err != nil || n != to-from || Peak(want) == 0 {
		t.Fatal("exported selection", n, err)
	}
}

func TestLoopPreviewSamplesClockAndCancellation(t *testing.T) {
	p := newTestPlayer(t, 8)
	feed(t, p, 8)
	a, err := p.Freeze(Rate, 8*Rate)
	if err != nil {
		t.Fatal(err)
	}
	var d Deck
	defer d.Close()
	// Exercise a single frame, a sub-block cut and an unaligned transition
	// from compressed history to the PCM tail.
	for _, length := range []int64{1, 7 * Rate / 1000, 3528} {
		from := int64(5*Rate - 1217)
		want, err := a.Samples(t.Context(), from, from+length)
		if err != nil {
			t.Fatal(err)
		}
		if err := d.Preview(a, from, from+length, true); err != nil {
			t.Fatal(err)
		}
		q := d.queue
		for deadline := time.Now().Add(2 * time.Second); len(q.blocks) < cap(q.blocks); {
			if time.Now().After(deadline) {
				t.Fatal("loop failed to fill read-ahead")
			}
			time.Sleep(time.Millisecond)
		}
		var position int64
		for _, frames := range []int64{length, 37, 3*block + 17, 2*length + 33} {
			out := make([]byte, frames*4)
			d.Render(out, 100)
			for i := range len(out) / 2 {
				if int16(le.Uint16(out[2*i:])) != want[(position*2+int64(i))%(length*2)] {
					t.Fatalf("loop of %d frames shifted at sample %d", length, i)
				}
			}
			position = (position + frames) % length
			head, ids, warnings := d.Drain()
			if head.Frame != position || head.Completed || head.Paused || len(ids) != 0 || len(warnings) != 0 {
				t.Fatal(position, head, ids, warnings)
			}
		}
		// Cancellation must also unblock a producer waiting on a full queue.
		go d.Close()
		select {
		case <-q.done:
		case <-time.After(time.Second):
			t.Fatal("loop worker leaked after close")
		}
		if d.Render(make([]byte, 4), 100) || d.Head().Length != 0 {
			t.Fatal("preview still owns output after close")
		}
	}
}
