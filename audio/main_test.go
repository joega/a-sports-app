package main

import (
	"bytes"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"strings"
	"testing"
	"time"
)

func TestMusic(t *testing.T) {
	p, err := newPlayer(true)
	if err != nil {
		t.Fatal(err)
	}
	if p.durationMs() < 60000 || len(p.peaks) != peakCount {
		t.Fatal("unexpected fixture length")
	}
	nonzero := 0
	for _, peak := range p.peaks {
		if peak < 0 || peak > 1 {
			t.Fatalf("out-of-range amplitude %g", peak)
		}
		if peak > 0.1 {
			nonzero++
		}
	}
	if nonzero < peakCount/2 {
		t.Fatal("quiet or invalid waveform")
	}

	p.seek(900)
	reference := p.pcm[p.frame*frameSize:][:4096]
	rendered := make([]byte, len(reference))
	p.volume = 0.5
	p.render(rendered, nil, uint32(len(rendered)/frameSize))
	for i := 0; i < len(reference); i += 2 {
		src := int16(binary.LittleEndian.Uint16(reference[i:]))
		dst := int16(binary.LittleEndian.Uint16(rendered[i:]))
		if dst != src/2 {
			t.Fatalf("incorrect gain at sample %d", i/2)
		}
	}
	if bytes.Equal(rendered, make([]byte, len(rendered))) {
		t.Fatal("no audio rendered")
	}
	p.frame = len(p.pcm)/frameSize - 1
	p.volume = 0
	p.render(rendered, nil, uint32(len(rendered)/frameSize))
	if p.frame != len(rendered)/frameSize-1 || !bytes.Equal(rendered, make([]byte, len(rendered))) {
		t.Fatal("mute or loop failed")
	}
}

func TestCommands(t *testing.T) {
	// Command parsing and bounds are independent of the native backend.
	p := &player{pcm: make([]byte, frameSize*32000), rate: 32000, volume: 0.68}
	requests := []struct {
		line string
		ok   bool
	}{
		{`{"v":1,"id":1,"op":"play"}`, false},
		{`{"v":2,"id":2,"op":"hello"}`, false},
		{`{"v":1,"id":3,"op":"hello"}`, true},
		{`{"v":1,"id":3,"op":"stop"}`, false},
		{`{"v":1,"id":4,"op":"volume","volume":0.25}`, true},
		{`{"v":1,"id":5,"op":"volume","volume":1.1}`, false},
		{`{"v":1,"id":6,"op":"volume"}`, false},
		{`{"v":1,"id":7,"op":"seek","positionMs":750}`, true},
		{`{"v":1,"id":8,"op":"seek","positionMs":-1}`, false},
		{`{"v":1,"id":9,"op":"seek","positionMs":1001}`, false},
		{`{"v":1,"id":10,"op":"seek","positionMs":null}`, false},
		{`{"v":1,"id":11,"op":"tune"}`, false},
		{`{"v":1,"id":12,"op":"quit"}`, true},
	}
	var in, out bytes.Buffer
	for _, r := range requests {
		fmt.Fprintln(&in, r.line)
	}
	if err := serve(p, &in, &out); err != nil {
		t.Fatal(err)
	}
	dec := json.NewDecoder(&out)
	for i, want := range requests {
		var got reply
		if err := dec.Decode(&got); err != nil {
			t.Fatal(err)
		}
		if got.OK != want.ok || got.OK != (got.Error == "") {
			t.Fatalf("response to %s: %+v", want.line, got)
		}
		if i == 11 && (got.Volume != 0.25 || got.Position != 750) {
			t.Fatal("bad command changed state")
		}
	}
	if dec.Decode(&reply{}) != io.EOF {
		t.Fatal("extra responses")
	}
	if err := serve(p, strings.NewReader(strings.Repeat("x", maxMessage)+"\n"), io.Discard); err == nil {
		t.Fatal("accepted oversized input")
	}
}

func TestNativeNullDevice(t *testing.T) {
	p, err := newPlayer(true)
	if err != nil {
		t.Fatal(err)
	}
	in, send := io.Pipe()
	out, receive := io.Pipe()
	defer send.Close()
	defer out.Close()
	// Permit cleanup on assertion failure and fail a stalled driver quickly.
	deadline := time.AfterFunc(10*time.Second, func() { send.Close(); out.Close() })
	defer deadline.Stop()
	done := make(chan error, 1)
	go func() {
		err := serve(p, in, receive)
		in.Close()
		receive.Close()
		done <- err
	}()
	dec := json.NewDecoder(out)
	read := func() reply {
		t.Helper()
		var r reply
		if err := dec.Decode(&r); err != nil {
			t.Fatal(err)
		}
		if !r.OK || r.Version != version || len(r.Peaks) != peakCount {
			t.Fatalf("bad snapshot: %s", r.Error)
		}
		return r
	}
	id := uint64(0)
	command := func(op string) reply {
		t.Helper()
		id++
		if err := json.NewEncoder(send).Encode(request{Version: version, ID: id, Op: op}); err != nil {
			t.Fatal(err)
		}
		for {
			r := read()
			if r.ID == 0 {
				continue
			}
			if r.ID != id {
				t.Fatalf("bad response id %d for %s", r.ID, op)
			}
			return r
		}
	}
	if r := command("hello"); r.Playing || r.Position != 0 {
		t.Fatal("autoplay")
	}
	if !command("play").Playing {
		t.Fatal("play failed")
	}
	for {
		r := read()
		if r.ID != 0 || !r.Playing {
			t.Fatal("invalid progress event")
		}
		if r.Position > 0 {
			break
		}
	}
	paused := command("pause")
	if paused.Playing || paused.Position == 0 {
		t.Fatal("pause failed")
	}
	if r := command("hello"); r.Position != paused.Position {
		t.Fatal("position moved while paused")
	}
	if r := command("play"); !r.Playing || r.Position < paused.Position {
		t.Fatal("resume failed")
	}
	if r := command("stop"); r.Playing || r.Position != 0 {
		t.Fatal("stop failed")
	}
	command("play")
	send.Close()
	// A pending tick can win the select before serve sees EOF. Keep reading
	// its progress frames so the synchronous output pipe cannot block shutdown.
	for {
		var r reply
		if err := dec.Decode(&r); err == io.EOF {
			break
		} else if err != nil {
			t.Fatal(err)
		}
		if !r.OK || r.Version != version || len(r.Peaks) != peakCount || r.ID != 0 || !r.Playing {
			t.Fatal("invalid progress event during shutdown")
		}
	}
	if err := <-done; err != nil && !errors.Is(err, io.EOF) {
		t.Fatal(err)
	}
	if p.device != nil || p.context != nil {
		t.Fatal("device still open after EOF")
	}
}
