package main

import (
	"context"
	"regexp"
	"slices"
	"time"

	"github.com/joega/a-sports-app/audio/internal/airplay"
	"github.com/joega/a-sports-app/audio/internal/relay"
)

type airplayVault interface {
	Remember(context.Context, relay.Device) error
	Restore(context.Context, relay.Device) error
	Forget(context.Context, string) error
	ClearSessions(string)
	HasCredentials(relay.Device) bool
}

var airplayOutputID = regexp.MustCompile(`^airplay-[0-9a-f]{32}$`)

// Saving requires a verified current endpoint. Forgetting uses only the
// opaque account ID, even when the receiver no longer appears in discovery.
func (r *radio) manageAirplay(c request) {
	o := r.routeState()
	o.mu.Lock()
	defer o.mu.Unlock()
	o.dirty = true
	if o.scanning || o.switching {
		return
	}
	if c.OutputID == nil || !airplayOutputID.MatchString(*c.OutputID) {
		o.problem = "Invalid AirPlay receiver."
		return
	}
	id, forget := *c.OutputID, c.Op == "forgetAirplay"
	var device relay.Device
	vault := r.vault
	if !forget {
		index := slices.IndexFunc(o.airplayDevices, func(d relay.Device) bool { return d.ID == id })
		if index < 0 || id != o.selected || o.unavailable || !vault.HasCredentials(o.airplayDevices[index]) {
			o.problem = "Select and pair this AirPlay receiver before saving its credentials."
			o.storageResult = &storageResult{ID: id}
			return
		}
		device = o.airplayDevices[index]
	}
	o.scanning = true
	o.problem = ""
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 12*time.Second)
		defer cancel()
		var err error
		switch {
		case !forget:
			err = vault.Remember(ctx, device)
		case c.Stored:
			err = vault.Forget(ctx, id)
		default:
			vault.ClearSessions(id)
		}
		o.mu.Lock()
		defer o.mu.Unlock()
		if forget && o.pairedID == id {
			o.pairedID = ""
		}
		if err != nil {
			o.problem = airplay.ErrStorage.Error()
		}
		o.scanning, o.dirty = false, true
		o.storageResult = &storageResult{ID: id, Forget: forget, OK: err == nil}
	}()
}
