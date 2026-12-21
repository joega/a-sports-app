package main

import (
	"fmt"
	"slices"
	"sync"

	"github.com/gen2brain/malgo"
	"github.com/joega/a-sports-app/audio/internal/airplay"
	"github.com/joega/a-sports-app/audio/internal/cast"
	"github.com/joega/a-sports-app/audio/internal/relay"
	"github.com/joega/a-sports-app/audio/internal/sonos"
)

// Only the control loop, the discovery worker and the output supervisor
// share this state. The render callback never needs the routing lock.
type outputRoutes struct {
	receivers, rooms, airplayDevices        []relay.Device
	mu                                      sync.Mutex
	devices                                 []outputDevice
	selected, pending, problem, pairing     string
	scanning, switching, unavailable, dirty bool
}

type outputSnapshot struct {
	Pairing  string         `json:"pairing,omitempty"`
	Devices  []outputDevice `json:"devices"`
	Selected string         `json:"selected"`
	Busy     bool           `json:"busy"`
	Error    string         `json:"error"`
}

func (p *player) routeState() *outputRoutes { return &p.routes }
func (r *radio) routeState() *outputRoutes  { return &r.output.routes }

func (o *outputRoutes) take() *outputSnapshot {
	o.mu.Lock()
	defer o.mu.Unlock()
	if !o.dirty {
		return nil
	}
	o.dirty = false
	return &outputSnapshot{Pairing: o.pairing, Devices: o.visible(), Selected: o.selected, Busy: o.scanning || o.switching, Error: o.problem}
}

func (o *outputRoutes) scan(list func() ([]outputDevice, error)) {
	o.mu.Lock()
	defer o.mu.Unlock()
	o.dirty = true
	if o.scanning || o.switching {
		return
	}
	o.scanning = true
	go func() {
		devices, err := list()
		o.mu.Lock()
		defer o.mu.Unlock()
		o.scanning, o.dirty = false, true
		if err != nil {
			o.problem = "Could not refresh audio outputs. Try again."
			return
		}
		o.devices = devices
		if !o.unavailable {
			o.problem = ""
		}
	}()
}

// Idle choices take effect on the next play. During playback, keep the
// current selection until the driver confirms that the new one opened.
func (o *outputRoutes) choose(id *string, active bool) bool {
	o.mu.Lock()
	defer o.mu.Unlock()
	o.dirty = true
	if o.scanning || o.switching {
		return false
	}
	if id == nil || (*id != "" && !slices.ContainsFunc(o.visible(), func(d outputDevice) bool { return d.ID == *id })) {
		o.problem = "Output unavailable. Refresh and choose another."
		return false
	}
	if !o.unavailable && o.selected == *id {
		o.problem = ""
		return false
	}
	o.problem = ""
	if !active {
		o.selected, o.unavailable = *id, false
		return false
	}
	o.pending, o.switching = *id, true
	return true
}

func (o *outputRoutes) interrupted() {
	o.mu.Lock()
	defer o.mu.Unlock()
	o.unavailable, o.dirty = true, true
	o.problem = "Audio output stopped. Choose an output and press Play."
}

func (o *outputRoutes) stopped() {
	o.mu.Lock()
	defer o.mu.Unlock()
	if o.switching || o.unavailable {
		if o.switching {
			o.selected = o.pending
		}
		o.switching, o.unavailable, o.problem, o.dirty = false, false, "", true
	}
}

// Only one supervisor opens devices. A switch may arrive while a previous
// open is blocked. Its refresh signal will perform that switch next.
func (o *outputRoutes) open(start func(string) error) error {
	o.mu.Lock()
	previous, switching := o.selected, o.switching
	target := previous
	if switching {
		target = o.pending
	}
	o.mu.Unlock()

	err := start(target)
	noStream := err == sonos.ErrNoStream
	airplayProblem := airplay.Problem(err)
	rollback := err != nil && switching && target != previous
	if rollback {
		target = previous
		err = start(previous)
	}

	o.mu.Lock()
	defer o.mu.Unlock()
	if switching || o.unavailable || err != nil {
		o.dirty, o.unavailable = true, err != nil
		if switching {
			o.selected, o.switching = target, false
		}
		switch {
		case airplayProblem != "" && (err == nil || !rollback):
			o.problem = airplayProblem
			if rollback {
				o.problem += " Previous output restored."
			}
		case noStream && (err == nil || !rollback):
			o.problem = fmt.Sprintf("Sonos didn’t connect. Check firewall access to TCP %d.", relay.Port)
			if rollback {
				o.problem += " Previous output restored."
			}
		case err == sonos.ErrUnavailable:
			o.problem = "Sonos stopped. Choose an output to resume."
		case err == cast.ErrUnavailable:
			o.problem = "Cast stopped. Choose an output to resume."
		case err != nil:
			o.problem = "Audio output unavailable. Choose another output."
		case rollback:
			o.problem = "Could not switch. Restored the previous output."
		default:
			o.problem = ""
		}
	}
	return err
}

func (p *player) playRouted() {
	if p.device != nil && p.device.IsStarted() {
		return
	}
	p.pause()
	// A failed sample open leaves its cursor paused and the picker usable.
	_ = p.routes.open(func(id string) error {
		return p.openOutput(id, malgo.DeviceCallbacks{Data: p.render})
	})
}
