package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/gen2brain/malgo"
	"github.com/joega/a-sports-app/audio/internal/airplay"
	"github.com/joega/a-sports-app/audio/internal/cast"
	"github.com/joega/a-sports-app/audio/internal/recording"
	"github.com/joega/a-sports-app/audio/internal/relay"
	"github.com/joega/a-sports-app/audio/internal/sonos"
)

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

func TestAirplayRouteAndLoss(t *testing.T) {
	testNetworkRouteAndLoss(t, "airplay-test", airplay.ErrUnavailable)
}
func TestCastRouteAndLoss(t *testing.T) { testNetworkRouteAndLoss(t, "cast-test", cast.ErrUnavailable) }
func TestSonosRouteAndLoss(t *testing.T) {
	testNetworkRouteAndLoss(t, "sonos-test", sonos.ErrUnavailable)
}

func testNetworkRouteAndLoss(t *testing.T, id string, unavailable error) {
	p, err := newOutput(true)
	if err != nil {
		t.Fatal(err)
	}
	p.rate = Rate
	o := p.routeState()

	var attempts atomic.Int32
	var remoteStop func()
	start := func(ctx context.Context, d relay.Device, stream relay.Stream, stop func()) (func(), error) {
		if d.ID != id {
			t.Error("bad receiver")
		}
		if attempts.Add(1) == 1 {
			return nil, unavailable
		}
		remoteStop = stop
		return func() {}, nil
	}
	var open deviceOpen
	if id == "cast-test" {
		o.receivers = []cast.Receiver{{ID: id}}
		open = p.radioOpener(start, nil, nil)
	} else if id == "airplay-test" {
		o.airplayDevices = []relay.Device{{ID: id}}
		open = p.radioOpener(nil, nil, start)
	} else {
		o.rooms = []sonos.Room{{ID: id}}
		open = p.radioOpener(nil, start, nil)
	}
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

func TestAirplayGameNight(t *testing.T) { testNetworkGameNight(t, "airplay-test") }
func TestCastGameNight(t *testing.T)    { testNetworkGameNight(t, "cast-test") }
func TestSonosGameNight(t *testing.T)   { testNetworkGameNight(t, "sonos-test") }

// Keep the production decoder, recorder, rewind ring and selected encoder in
// the loop. Only the receiver transport and station are fixtures.
func testNetworkGameNight(t *testing.T, output string) {
	var opens, sessions atomic.Int32
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		opens.Add(1)
		w.Write(fixture[:80000])
		w.(http.Flusher).Flush()
		<-r.Context().Done()
	}))
	t.Cleanup(server.Close)
	d := testDVR(t, t.TempDir())
	start := func(ctx context.Context, _ relay.Device, stream relay.Stream, stopped func()) (func(), error) {
		sessions.Add(1)
		ctx, cancel := context.WithCancel(ctx)
		done := make(chan struct{})
		go func() {
			defer close(done)
			_ = stream(ctx, io.Discard)
			stopped()
		}()
		return func() { cancel(); <-done }, nil
	}
	if output == "cast-test" {
		d.startCast = start
		d.output.routes.receivers = []cast.Receiver{{ID: output, Name: "TV"}}
	} else {
		if output == "airplay-test" {
			d.startAirplay = start
			d.prepareAirplay = func(context.Context, relay.Device, func() string) error { return nil }
			d.output.routes.airplayDevices = []relay.Device{{ID: output, Name: "TV"}}
		} else {
			d.startSonos = start
			d.output.routes.rooms = []sonos.Room{{ID: output, Name: "Den + Kitchen"}}
		}
	}
	apply := func(cmd request) {
		t.Helper()
		if err := d.apply(cmd); err != nil {
			t.Fatal(err)
		}
	}
	route := func(id string) {
		t.Helper()
		apply(request{Op: "output", OutputID: &id})
		if d.verification != nil {
			waitDVR(t, d, func(s reply) bool { return d.verification == nil })
		}
		if s := awaitOutputs(t, d.routeState()); s.Selected != id || s.Error != "" {
			t.Fatal(s)
		}
	}
	schedule := recording.Schedule{StationID: "custom-test", StationName: "Test", StreamURL: server.URL, Label: "Game"}
	apply(request{Op: "tune", Station: schedule.StationID, Generation: 1, StreamURL: server.URL})
	waitDVR(t, d, func(s reply) bool { return s.Playing && s.Position > 0 && s.Duration > 4000 })
	s := dvrCommand(t, d, libraryRequest{Action: "record", DurationMinutes: 1, Schedule: schedule}, false)
	row := s.Library.Recordings[0]
	route(output)
	waitDVR(t, d, func(s reply) bool { return s.Playing && s.Position > 500 })
	apply(request{Op: "pause"})
	pos := 250
	apply(request{Op: "seek", Position: &pos})
	route("")
	if s := d.snapshot(1, nil); s.Position != pos || s.State != "paused" || s.Generation != 1 {
		t.Fatal("lost rewind on return")
	}
	route(output)
	apply(request{Op: "play"})
	waitDVR(t, d, func(s reply) bool { return s.Playing && s.Position > 1000 })
	if opens.Load() != 2 || d.store.Snapshot().ActiveCount != 1 {
		t.Fatal("switch disturbed independent streams")
	}
	s = dvrCommand(t, d, libraryRequest{Action: "stopRecord", ID: row.ID}, false)
	if s.Library.ActiveCount != 0 {
		s = waitDVR(t, d, func(s reply) bool { return s.Library != nil && s.Library.ActiveCount == 0 })
	}
	if !s.Library.Recordings[0].Playable {
		t.Fatal("capture unavailable")
	}
	dvrCommand(t, d, libraryRequest{Action: "playSaved", ID: row.ID, Kind: "recording"}, false)
	waitDVR(t, d, func(s reply) bool { return s.SavedID == row.ID && s.Playing && s.Position > 250 })
	if sessions.Load() != 3 {
		t.Fatal("saved playback did not use the selected receiver")
	}
	route("")
	waitDVR(t, d, func(s reply) bool { return s.SavedID == row.ID && s.Playing && s.Position > 350 })
}

func TestSonosDiscoveryAndPrivacy(t *testing.T) {
	r, err := newRadio(true)
	if err != nil {
		t.Fatal(err)
	}
	defer r.close()
	o := r.routeState()
	if err := r.apply(request{Op: "sonosOutputs"}); err != nil {
		t.Fatal(err)
	}
	if s := o.take(); s.Busy || s.Error == "" || len(s.Devices) != 0 {
		t.Fatal(s)
	}
	o.scanCast(func() ([]cast.Receiver, error) { return []cast.Receiver{{ID: "cast-test", Name: "TV"}}, nil })
	awaitOutputs(t, o)
	o.scanSonos(func() ([]sonos.Room, error) {
		return []sonos.Room{{ID: "sonos-test", Name: "  Den +\nKitchen ", Address: netip.MustParseAddrPort("192.168.1.11:1400")}}, nil
	})
	awaitOutputs(t, o)
	o.scan(r.output.listOutputs)
	s := awaitOutputs(t, o)
	data, _ := json.Marshal(s)
	if len(s.Devices) != 3 || s.Devices[0].ID != "cast-test" || s.Devices[1].Name != "Den + Kitchen" || bytes.Contains(data, []byte("192.168.")) {
		t.Fatal(s)
	}
	o.scanSonos(func() ([]sonos.Room, error) { return nil, errors.New("private address") })
	if s := awaitOutputs(t, o); len(s.Devices) != 3 || s.Error == "" || bytes.Contains([]byte(s.Error), []byte("private address")) {
		t.Fatal(s)
	}
	o.scanSonos(func() ([]sonos.Room, error) { return nil, nil })
	if s := awaitOutputs(t, o); len(s.Devices) != 2 || s.Error == "" || s.Devices[0].ID != "cast-test" {
		t.Fatal(s)
	}
	id := "sonos-test"
	if o.choose(&id, true) {
		t.Fatal("stale room")
	}
}

func TestNetworkOutputCapacity(t *testing.T) {
	o := outputRoutes{}
	for i := range 16 {
		o.rooms = append(o.rooms, sonos.Room{ID: fmt.Sprintf("sonos-%d", i)})
		o.receivers = append(o.receivers, cast.Receiver{ID: fmt.Sprintf("cast-%d", i)})
		o.devices = append(o.devices, outputDevice{ID: fmt.Sprintf("local-%d", i)})
	}
	for slot, selected := range map[int]string{11: "cast-15", 23: "sonos-15", 31: "local-15"} {
		o.selected = selected
		rows := o.visible()
		if len(rows) != 32 || rows[slot].ID != selected || rows[24].ID != "local-0" {
			t.Fatal("output list lost active or local devices", rows)
		}
	}
}

func TestSonosFirewallHint(t *testing.T) {
	const id = "sonos-test"
	for _, active := range []bool{true, false} {
		o := outputRoutes{rooms: []sonos.Room{{ID: id}}}
		selected := id
		o.choose(&selected, active)
		err := o.open(func(target string) error {
			if target == id {
				return sonos.ErrNoStream
			}
			return nil
		})
		s := o.take()
		if s.Busy || !strings.Contains(s.Error, "TCP 24783") || strings.Contains(s.Error, "restored") != active {
			t.Fatal(s)
		}
		if active && (err != nil || s.Selected != "") || !active && (err != sonos.ErrNoStream || s.Selected != id) {
			t.Fatal(err, s)
		}
	}
}
