package main

import (
	"bytes"
	"os"
	"path/filepath"
	"slices"
	"testing"
	"time"
)

func growingPart(path string, length int64) Part {
	return Part{"chase", length, func() (string, error) { return path, nil }}
}

// Collect only rendered source frames, excluding silence during read-ahead.
func renderGrowing(t *testing.T, d *Deck) []byte {
	t.Helper()
	var heard []byte
	buf := make([]byte, 4*733)
	deadline := time.Now().Add(3 * time.Second)
	for {
		h := d.Head()
		if h.Waiting || h.Completed {
			return heard
		}
		if h.Paused || time.Now().After(deadline) {
			t.Fatalf("stalled: %+v", h)
		}
		d.Render(buf, 100)
		advance := d.Head().Frame - h.Frame
		if advance == 0 {
			time.Sleep(time.Millisecond)
		}
		if h.Speed == 1 {
			heard = append(heard, buf[:4*advance]...)
		}
	}
}

func TestGrowingDeckAppendAndPublish(t *testing.T) {
	path := filepath.Join(t.TempDir(), "capture.partial")
	w, err := newOpusWriter(path)
	if err != nil {
		t.Fatal(err)
	}
	defer func() {
		if w != nil {
			w.finish()
		}
	}()
	var written int64
	appendTone := func(n int) int64 {
		t.Helper()
		samples := make([]int16, 2*n)
		for i := range n {
			v := tone(int(written) + i)
			samples[2*i], samples[2*i+1] = v, v
		}
		if err := w.write(samples); err != nil {
			t.Fatal(err)
		}
		written += int64(n)
		r, err := probeOpus(t.Context(), path)
		if err != nil {
			t.Fatal(err)
		}
		return frames(r.DurationSeconds)
	}
	var d Deck
	defer d.Close()
	first := appendTone(Rate / 2)
	if err := d.PlayGrowing(growingPart(path, first), 0, 1, false); err != nil {
		t.Fatal(err)
	}
	heard := renderGrowing(t, &d)
	silence := bytes.Repeat([]byte{1}, 4096)
	if !d.Render(silence, 100) || !bytes.Equal(silence, make([]byte, len(silence))) {
		t.Fatal("edge leaked live audio")
	}
	if h, ids, warnings := d.Drain(); !h.Waiting || h.Completed || h.Frame != first || len(ids)+len(warnings) != 0 {
		t.Fatal(h, ids, warnings)
	}

	d.Pause(true)
	next := appendTone(Rate / 2)
	if err := d.UpdateGrowing("chase", next, false); err != nil {
		t.Fatal(err)
	}
	d.Render(silence, 100)
	if h := d.Head(); !h.Paused || h.Waiting || h.Frame != first || h.Length != next || next <= first {
		t.Fatal(h)
	}
	d.Pause(false)
	heard = append(heard, renderGrowing(t, &d)...)
	appendTone(Rate/3 + 123)
	result := w.finish()
	w = nil
	if result.Err != nil {
		t.Fatal(result.Err)
	}
	final := filepath.Join(filepath.Dir(path), "capture.opus")
	if err := os.Rename(path, final); err != nil {
		t.Fatal(err)
	}
	if err := d.UpdateGrowing("chase", written, true); err != nil {
		t.Fatal(err)
	}
	heard = append(heard, renderGrowing(t, &d)...)
	if h, ids, warnings := d.Drain(); h.Growing || !h.Completed || h.Frame != written || !slices.Equal(ids, []string{"chase"}) || len(warnings) != 0 {
		t.Fatal(h, ids, warnings)
	}
	file, err := OpenSaved(final, written)
	if err != nil {
		t.Fatal(err)
	}
	defer file.Close()
	want := make([]int16, written*2)
	if n, err := file.ReadPCM(want); err != nil || int64(n) != written || int64(len(heard)) != 4*written {
		t.Fatal(n, err, len(heard))
	}
	for i, v := range want {
		if int16(le.Uint16(heard[2*i:])) != v {
			t.Fatalf("discontinuity at sample %d", i)
		}
	}
}

func TestGrowingDeckSeekAndEqualFinalEdge(t *testing.T) {
	const length = Rate + 135
	p := growingPart(savedTone(t, length, false), length)
	var d Deck
	defer d.Close()
	for _, speed := range []float64{.75, 1, 1.5, 2} {
		for _, start := range []int64{length, Rate / 3, 0} {
			if err := d.PlayGrowing(p, start, speed, true); err != nil {
				t.Fatal(err)
			}
			if h := d.Head(); h.Frame != start || !h.Paused || !h.Growing {
				t.Fatal(h)
			}
			if err := d.UpdateGrowing("chase", length-1, false); err == nil {
				t.Fatal("accepted shrinking length")
			}
			d.Pause(false)
			renderGrowing(t, &d)
			if h := d.Head(); h.Frame != length || !h.Waiting {
				t.Fatal(h)
			}
			if err := d.UpdateGrowing("chase", length, true); err != nil {
				t.Fatal(err)
			}
			if h, ids, warnings := d.Drain(); !h.Completed || !h.Paused || h.Growing || len(ids) != 1 || len(warnings) != 0 {
				t.Fatal(h, ids, warnings)
			}
		}
	}
}

func TestGrowingDeckCancelAndReplace(t *testing.T) {
	p := growingPart(savedTone(t, Rate*3, false), Rate*3)
	var d Deck
	defer d.Close()
	for _, start := range []int64{0, p.Frames} {
		if err := d.PlayGrowing(p, start, 1, true); err != nil {
			t.Fatal(err)
		}
		if err := d.PlayGrowing(growingPart(filepath.Join(t.TempDir(), "missing"), Rate), 0, 1, false); err == nil {
			t.Fatal("accepted missing part")
		}
		if h := d.Head(); h.Frame != start || !h.Growing {
			t.Fatal(h)
		}
		done := d.queue.done
		d.Close()
		select {
		case <-done:
		default:
			t.Fatal("worker outlived Close")
		}
	}
}

func TestGrowingDeckPublishWhilePaused(t *testing.T) {
	const length = 3*Rate + 25
	path := savedTone(t, length, false)
	// Advertise a complete prefix even though more data is already on disk.
	s, err := OpenSaved(path, length)
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	for seq := 2; seq < 13; seq++ {
		if err := s.pageAt(seq, true); err != nil {
			t.Fatal(err)
		}
	}
	prefix := s.index[12].granule - s.skip
	more := s.index[13].granule - s.skip
	for _, speed := range []float64{.75, 1, 1.5, 2} {
		var d Deck
		if err := d.PlayGrowing(growingPart(path, prefix), Rate/4, speed, true); err != nil {
			t.Fatal(err)
		}
		if err := d.UpdateGrowing("chase", more, false); err != nil {
			t.Fatal(err)
		}
		if err := d.UpdateGrowing("chase", length, true); err != nil {
			t.Fatal(err)
		}
		if h := d.Head(); h.Growing || !h.Paused || h.Length != length || h.Frame != Rate/4 {
			t.Fatal(h)
		}
		d.Pause(false)
		renderGrowing(t, &d)
		if h, ids, warnings := d.Drain(); h.Frame != length || !h.Completed || len(ids) != 1 || len(warnings) != 0 {
			t.Fatal(h, ids, warnings)
		}
		d.Close()
	}
}
