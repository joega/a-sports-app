package main

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestCastAudio(t *testing.T) {
	ctx, cancel := context.WithCancel(t.Context())
	defer cancel()
	var data bytes.Buffer
	var ticks int
	start := time.Now()
	err := castStream(func(out, _ []byte, frames uint32) {
		ticks++
		if frames != 960 || len(out) != 3840 {
			t.Fatal("unexpected render block")
		}
		for i := range out {
			out[i] = byte(i)
		}
		if ticks == 30 {
			cancel()
		}
	})(ctx, &data)
	if !errors.Is(err, context.Canceled) || time.Since(start) < 550*time.Millisecond {
		t.Fatal("unpaced stream", err)
	}
	f := filepath.Join(t.TempDir(), "stream.ogg")
	if err := os.WriteFile(f, data.Bytes(), 0600); err != nil {
		t.Fatal(err)
	}
	file, err := OpenSaved(f, Rate/4)
	if err != nil {
		t.Fatal(err)
	}
	defer file.Close()
	buf := make([]int16, 4096)
	n, err := file.ReadPCM(buf)
	if err != nil || n < 1000 {
		t.Fatal("failed to decode relay", n, err)
	}
	for _, v := range buf {
		if v != 0 {
			return
		}
	}
	t.Fatal("encoded silence")
}
