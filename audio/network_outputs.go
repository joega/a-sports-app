package main

import (
	"context"
	"strings"

	"github.com/gen2brain/malgo"
	"github.com/joega/a-sports-app/audio/internal/airplay"
	"github.com/joega/a-sports-app/audio/internal/cast"
	"github.com/joega/a-sports-app/audio/internal/relay"
	"github.com/joega/a-sports-app/audio/internal/sonos"
)

// Keep addresses inside the helper. When all four lists are large, leave
// room for local outputs and keep the current selection visible.
func (o *outputRoutes) visible() []outputDevice {
	out := make([]outputDevice, 0, 32)
	c, s, a := len(o.receivers), len(o.rooms), len(o.airplayDevices)
	for c+s+a+min(len(o.devices), 8) > cap(out) {
		switch max(c, s, a) {
		case a:
			a--
		case s:
			s--
		default:
			c--
		}
	}
	// If a list is truncated, reserve its last slot for the active row.
	appendRow := func(d outputDevice, limit int) {
		if len(out) < limit {
			out = append(out, d)
		} else if d.ID == o.selected {
			out[limit-1] = d
		}
	}
	for _, d := range o.receivers {
		appendRow(outputDevice{d.ID, d.Name}, c)
	}
	for _, d := range o.rooms {
		appendRow(outputDevice{d.ID, d.Name}, c+s)
	}
	for _, d := range o.airplayDevices {
		appendRow(outputDevice{d.ID, d.Name}, c+s+a)
	}
	for _, d := range o.devices {
		appendRow(d, cap(out))
	}
	return out
}

type discoverOutputsFunc func() ([]relay.Device, error)

func (o *outputRoutes) scanAirplay(discover discoverOutputsFunc) {
	o.scanNetwork("AirPlay", &o.airplayDevices, discover)
}

func (o *outputRoutes) scanCast(discover discoverOutputsFunc) {
	o.scanNetwork("Cast", &o.receivers, discover)
}

func (o *outputRoutes) scanSonos(discover discoverOutputsFunc) {
	o.scanNetwork("Sonos", &o.rooms, discover)
}

// Each action browses just one service. Neither native refresh nor a scan
// for another provider erases the user's previous results.
func (o *outputRoutes) scanNetwork(provider string, target *[]relay.Device, discover discoverOutputsFunc) {
	o.mu.Lock()
	defer o.mu.Unlock()
	o.dirty = true
	if o.scanning || o.switching {
		return
	}
	if discover == nil {
		o.problem = provider + " is disabled for silent tests."
		return
	}
	o.scanning = true
	go func() {
		devices, err := discover()
		o.mu.Lock()
		defer o.mu.Unlock()
		o.scanning, o.dirty = false, true
		if err != nil {
			o.problem = provider + " discovery unavailable. Check your local network."
			return
		}
		*target = nil
		for _, d := range devices {
			d.Name = cleanOutputName(d.Name)
			if d.Name == "" {
				continue
			}
			*target = append(*target, d)
			if len(*target) == 16 {
				break
			}
		}
		o.problem = ""
		if len(*target) == 0 {
			o.problem = "No " + provider + " devices found. Check that you’re on the same network."
		}
	}()
}

func (o *outputRoutes) receiver(id string) (relay.Device, bool) {
	o.mu.Lock()
	defer o.mu.Unlock()
	for _, list := range [][]relay.Device{o.receivers, o.rooms, o.airplayDevices} {
		for _, d := range list {
			if d.ID == id {
				return d, o.switching
			}
		}
	}
	return relay.Device{}, false
}

type networkStart func(context.Context, relay.Device, relay.Stream, func()) (func(), error)

func (p *player) radioOpener(startCast, startSonos, startAirplay networkStart) deviceOpen {
	// A remote stop or takeover must wait for an explicit output change.
	var lastRemote string
	return func(ctx context.Context, cb malgo.DeviceCallbacks) (func(), error) {
		var stop func()
		err := p.routes.open(func(id string) error {
			if ctx.Err() != nil {
				return ctx.Err()
			}
			var start networkStart
			var stream relay.Stream
			var unavailable error
			switch {
			case strings.HasPrefix(id, "airplay-"):
				start, stream, unavailable = startAirplay, airplayStream(cb.Data), airplay.ErrUnavailable
			case strings.HasPrefix(id, "cast-"):
				start, stream, unavailable = startCast, castStream(cb.Data), cast.ErrUnavailable
			case strings.HasPrefix(id, "sonos-"):
				start, stream, unavailable = startSonos, sonosStream(cb.Data), sonos.ErrUnavailable
			default:
				lastRemote = ""
				stop = p.pause
				return p.openOutput(id, cb)
			}
			device, retry := p.routes.receiver(id)
			if start == nil || device.ID == "" || lastRemote == id && !retry {
				return unavailable
			}
			lastRemote = id
			var err error
			stop, err = start(ctx, device, stream, cb.Stop)
			return err
		})
		return stop, err
	}
}
