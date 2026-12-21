package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"net/netip"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"

	"github.com/gen2brain/malgo"
	"github.com/joega/a-sports-app/audio/internal/cast"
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

func TestCastDiscoveryAndPrivacy(t *testing.T) {
	r, err := newRadio(true)
	if err != nil {
		t.Fatal(err)
	}
	defer r.close()
	if err := r.apply(request{Op: "castOutputs"}); err != nil {
		t.Fatal(err)
	}
	o := r.routeState()
	if s := o.take(); s.Busy || s.Error == "" || len(s.Devices) > 0 {
		t.Fatal("silent helper attempted discovery")
	}
	o.scanCast(func() ([]cast.Receiver, error) {
		return []cast.Receiver{{ID: "cast-test", Name: " Living\nRoom  ", Address: netip.MustParseAddrPort("192.168.1.8:8009")}}, nil
	})
	snap := awaitOutputs(t, o)
	if len(snap.Devices) != 1 || snap.Devices[0].Name != "Living Room" {
		t.Fatal(snap)
	}
	raw, _ := json.Marshal(snap)
	if bytes.Contains(raw, []byte("192.168.")) {
		t.Fatal("leaked address")
	}
	o.scan(r.output.listOutputs)
	snap = awaitOutputs(t, o)
	if len(snap.Devices) != 2 || snap.Devices[0].ID != "cast-test" {
		t.Fatal(snap)
	}
	o.scanCast(func() ([]cast.Receiver, error) { return nil, nil })
	if s := awaitOutputs(t, o); len(s.Devices) != 1 || s.Error == "" {
		t.Fatal(s)
	}
	id := "cast-test"
	if o.choose(&id, true) {
		t.Fatal("stale receiver was selectable")
	}
}

func TestCastRouteAndLoss(t *testing.T) {
	p, err := newOutput(true)
	if err != nil {
		t.Fatal(err)
	}
	p.rate = Rate
	o := p.routeState()
	id := "cast-test"
	o.receivers = []cast.Receiver{{ID: id}}
	var attempts atomic.Int32
	var remoteStop func()
	open := p.radioOpener(func(ctx context.Context, d cast.Receiver, stream cast.Stream, stop func()) (func(), error) {
		if d.ID != id {
			t.Error("bad receiver")
		}
		if attempts.Add(1) == 1 {
			return nil, cast.ErrUnavailable
		}
		remoteStop = stop
		return func() {}, nil
	})
	// A refused launch reopens the native speaker. A later intentional
	// remote stop waits for the user's choice instead of stealing it back.
	cb := malgo.DeviceCallbacks{Data: func(out, _ []byte, _ uint32) { clear(out) }, Stop: func() {}}
	if !o.choose(&id, true) {
		t.Fatal("no switch")
	}
	closeDevice, err := open(t.Context(), cb)
	if err != nil {
		t.Fatal(err)
	}
	closeDevice()
	if s := o.take(); s.Error == "" || s.Selected != "" || s.Busy {
		t.Fatal(s)
	}
	if !o.choose(&id, true) {
		t.Fatal("no retry")
	}
	m := superviseOutput(t.Context(), func([]byte) {}, open, 50*time.Millisecond)
	defer m.close()
	if s := awaitOutputs(t, o); s.Selected != id || s.Error != "" {
		t.Fatal(s)
	}
	remoteStop()
	if s := awaitOutputs(t, o); s.Error == "" || s.Selected != id {
		t.Fatal(s)
	}
	time.Sleep(180 * time.Millisecond)
	if attempts.Load() != 2 {
		t.Fatal("reclaimed receiver")
	}
	system := ""
	if !o.choose(&system, true) {
		t.Fatal("default unavailable")
	}
	m.refresh()
	if s := awaitOutputs(t, o); s.Error != "" || s.Selected != "" {
		t.Fatal(s)
	}
}
