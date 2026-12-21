// Adapted from Yakker d1449db, tools/go-player/engine (licenses/yakker.txt).
package main

import (
	"bytes"
	"crypto/sha256"
	"errors"
	"fmt"
	"io"
	"math"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/joega/a-sports-app/audio/internal/recording"
)

func TestRecordingPagesSurviveInterruption(t *testing.T) {
	path := filepath.Join(t.TempDir(), "part.partial")
	w, err := newOpusWriter(path)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := newOpusWriter(path); !errors.Is(err, os.ErrExist) {
		t.Fatal("output was not exclusive", err)
	}
	var samples stereo
	for i := range 100 {
		for j := range block {
			v := tone(i*block + j)
			samples[j*2], samples[j*2+1] = v, v
		}
		if err := w.write(samples[:]); err != nil {
			t.Fatal(err)
		}
	}
	before, err := probeOpus(t.Context(), path)
	if err != nil || before.DurationSeconds < 1.5 {
		t.Fatalf("live prefix: %+v %v", before, err)
	}
	result := w.finish()
	final, err := probeOpus(t.Context(), path)
	if result.Err != nil || err != nil || math.Abs(final.DurationSeconds-2) > 0.0001 || result.Bytes != final.Bytes {
		t.Fatal(result, final, err)
	}
	raw, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if result.AudioSHA256 != fmt.Sprintf("%x", sha256.Sum256(raw)) {
		t.Fatal("file fingerprint mismatch")
	}
	last := bytes.LastIndex(raw, []byte("OggS"))
	for _, n := range []int{last + 1, last + 25, len(raw) - 1} {
		if err = os.WriteFile(path, raw[:n], 0600); err != nil {
			t.Fatal(err)
		}
		got, err := probeOpus(t.Context(), path)
		if err != nil || got.DurationSeconds < 1.5 || got.DurationSeconds >= 2 {
			t.Fatal(got, err)
		}
	}
	raw[30] ^= 1
	if err = os.WriteFile(path, raw, 0600); err != nil {
		t.Fatal(err)
	}
	if _, err = probeOpus(t.Context(), path); err == nil {
		t.Fatal("accepted damaged header")
	}
}

func TestCaptureWindowTrimsOlderBurstAndBoundsDuration(t *testing.T) {
	var got []int16
	w := captureWindow{limit: Rate + 1, write: func(s []int16) error { got = append(got, s...); return nil }}
	pcm := make([]int16, Rate*2*9+42)
	for i := range pcm {
		pcm[i] = int16(i)
	}
	for _, chunk := range [][]int16{pcm[:4012], pcm[4012:]} {
		if err := w.push(chunk); err != nil {
			t.Fatal(err)
		}
	}
	w.first = time.Now().Add(-2 * time.Second)
	if err := w.push([]int16{5, 6, 7, 8}); err != nil {
		t.Fatal(err)
	}
	want := pcm[len(pcm)-2*Rate:]
	if len(got) != Rate*2+2 || !slices.Equal(got[:Rate*2], want) || got[Rate*2] != 5 {
		t.Fatal(len(got))
	}
}

func TestRecordingIndependentStream(t *testing.T) {
	p := newTestPlayer(t, 6)
	feed(t, p, 4)
	seekFrame(p, Rate)
	before, err := p.Freeze(0, p.end)
	if err != nil {
		t.Fatal(err)
	}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "audio/mpeg")
		w.Write(fixture[:30000])
	}))
	defer srv.Close()
	var rec Recorder
	path := filepath.Join(t.TempDir(), "second.partial")
	job, err := rec.Start(t.Context(), recording.CaptureOptions{URL: srv.URL, Path: path, End: time.Now().Add(time.Minute)})
	if err != nil {
		t.Fatal(err)
	}
	defer job.Stop()
	out := make([]byte, 4*Rate)
	p.Render(out)
	feed(t, p, 1)
	result := <-job.Done()
	if result.DurationSeconds < .9 || result.Bytes <= 0 || result.StartedAt.IsZero() || !errors.Is(result.Err, io.EOF) {
		t.Fatalf("unexpected capture result %+v", result)
	}
	if err := verifyClip(t.Context(), path, int64(math.Round(result.DurationSeconds*Rate))); err != nil {
		t.Fatal(err)
	}
	if end, cursor, _ := p.Stats(); end != 5*Rate || cursor != 2*Rate {
		t.Fatal(end, cursor)
	}
	after, err := p.Freeze(0, before.Frames())
	if err != nil {
		t.Fatal(err)
	}
	x, err := before.Samples(t.Context(), 0, Rate)
	if err != nil {
		t.Fatal(err)
	}
	y, err := after.Samples(t.Context(), 0, Rate)
	if err != nil || !slices.Equal(x, y) {
		t.Fatal("recording disturbed live history", err)
	}
}

func TestEmptyRecordingDropsOnlyOwnedPlaceholder(t *testing.T) {
	for _, replace := range []bool{false, true} {
		t.Run(fmt.Sprint(replace), func(t *testing.T) {
			path := filepath.Join(t.TempDir(), "part.partial")
			w, err := newOpusWriter(path)
			if err != nil {
				t.Fatal(err)
			}
			if replace {
				if err := os.Rename(path, path+".moved"); err != nil {
					w.finish()
					t.Skipf("cannot move open output: %v", err)
				}
				if err := os.WriteFile(path, nil, 0600); err != nil {
					w.finish()
					t.Fatal(err)
				}
			}
			result := w.finish()
			_, err = os.Lstat(path)
			if replace && err != nil {
				t.Fatalf("removed replacement: %v", err)
			}
			if !replace && (!errors.Is(err, os.ErrNotExist) || result.Err != nil) {
				t.Fatalf("empty output survived: stat=%v, finish=%v", err, result.Err)
			}
		})
	}
}
