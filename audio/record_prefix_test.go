package main

import (
	"math"
	"os"
	"path/filepath"
	"testing"
)

func TestRecordingPrefixTracksWrittenGranules(t *testing.T) {
	path := filepath.Join(t.TempDir(), "live.partial")
	w, err := newOpusWriter(path)
	if err != nil {
		t.Fatal(err)
	}
	job := capture{prefix: &w.prefix}
	stat := func() os.FileInfo {
		t.Helper()
		info, err := os.Stat(path)
		if err != nil {
			t.Fatal(err)
		}
		return info
	}
	empty := stat()
	if job.GrowingFrames(empty) != 0 {
		t.Fatal("published before first page")
	}
	for _, n := range []int{Rate / 2, Rate/2 + 132, Rate * 2} {
		if err := w.write(make([]int16, 2*n)); err != nil {
			t.Fatal(err)
		}
		prefix, err := probeOpus(t.Context(), path)
		if err != nil {
			t.Fatal(err)
		}
		got := job.GrowingFrames(stat())
		if got != int64(math.Round(prefix.DurationSeconds*Rate)) || got >= w.samples {
			t.Fatal(got, prefix, w.samples)
		}
	}
	result := w.finish()
	if result.Err != nil || job.GrowingFrames(stat()) != w.samples || job.GrowingFrames(empty) != 0 {
		t.Fatal(result, w.samples)
	}
	if err := os.Rename(path, path+".old"); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, make([]byte, result.Bytes), 0600); err != nil {
		t.Fatal(err)
	}
	if job.GrowingFrames(stat()) != 0 {
		t.Fatal("published a replacement file")
	}
}
