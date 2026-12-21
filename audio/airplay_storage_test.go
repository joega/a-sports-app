package main

import (
	"context"
	"errors"
	"slices"
	"testing"
	"time"

	"github.com/joega/a-sports-app/audio/internal/airplay"
	"github.com/joega/a-sports-app/audio/internal/relay"
)

const vaultID = "airplay-0123456789abcdef0123456789abcdef"

type fakeVault struct {
	paired bool
	err    error
	calls  []string
	gate   chan struct{}
}

func (f *fakeVault) HasCredentials(d relay.Device) bool { return f.paired && d.ID == vaultID }
func (f *fakeVault) Remember(ctx context.Context, d relay.Device) error {
	if f.gate != nil {
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-f.gate:
		}
	}
	f.calls = append(f.calls, "save "+d.ID)
	return f.err
}
func (f *fakeVault) Restore(_ context.Context, d relay.Device) error {
	f.calls = append(f.calls, "load "+d.ID)
	return f.err
}
func (f *fakeVault) Forget(_ context.Context, id string) error {
	f.calls = append(f.calls, "delete "+id)
	return f.err
}
func (f *fakeVault) ClearSessions(id string) { f.calls = append(f.calls, "clear "+id) }

func TestAirplayStorage(t *testing.T) {
	vault := &fakeVault{paired: true, gate: make(chan struct{})}
	r := &radio{output: &player{}, vault: vault}
	o := r.routeState()
	id := vaultID
	o.airplayDevices = []relay.Device{{ID: id}}
	save := request{Op: "rememberAirplay", OutputID: &id}
	forget := request{Op: "forgetAirplay", OutputID: &id, Stored: true}
	result := func(deleted, ok bool) {
		t.Helper()
		s := awaitOutputs(t, o)
		if s.Storage == nil || *s.Storage != (storageResult{ID: id, Forget: deleted, OK: ok}) || (s.Error == "") != ok {
			t.Fatal(s)
		}
		if deleted && s.Paired {
			t.Fatal("forgotten pairing still advertised")
		}
	}
	r.apply(save)
	result(false, false) // not selected
	o.selected = id
	vault.paired = false
	r.apply(save)
	result(false, false) // no credentials
	o.pairedID, vault.paired = id, true
	r.apply(save)
	r.apply(forget)
	if s := o.take(); !s.Busy || s.Storage != nil {
		t.Fatal(s)
	}
	close(vault.gate)
	result(false, true)
	o.airplayDevices = nil
	vault.err = errors.New("private backend details")
	r.apply(forget)
	result(true, false)
	if o.problem != airplay.ErrStorage.Error() {
		t.Fatal("unsanitized vault error")
	}
	vault.err = nil
	r.apply(forget)
	result(true, true)
	forget.Stored = false
	r.apply(forget)
	result(true, true)
	invalid := "local-a"
	r.apply(request{Op: "forgetAirplay", OutputID: &invalid, Stored: true})
	if s := awaitOutputs(t, o); s.Error == "" || s.Storage != nil {
		t.Fatal(s)
	}
	if !slices.Equal(vault.calls, []string{"save " + id, "delete " + id, "delete " + id, "clear " + id}) {
		t.Fatal(vault.calls)
	}
}

func TestAirplayRestore(t *testing.T) {
	for _, tc := range []struct{ stored, paired, failed bool }{
		{false, false, false}, {true, true, false}, {true, true, true},
	} {
		vault := &fakeVault{paired: tc.paired}
		if tc.failed {
			vault.err = errors.New("private backend details")
		}
		r := &radio{output: &player{}, vault: vault}
		id := vaultID
		o := r.routeState()
		o.airplayDevices = []relay.Device{{ID: id}}
		r.prepareAirplay = func(context.Context, relay.Device, func() string) error {
			vault.calls = append(vault.calls, "prepare")
			return nil
		}
		r.apply(request{Op: "output", OutputID: &id, Stored: tc.stored, DelayMs: 700})
		for until := time.Now().Add(time.Second); r.verification != nil && time.Now().Before(until); {
			r.finishVerification()
			time.Sleep(time.Millisecond)
		}
		s := o.take()
		if s == nil || s.Busy || s.Selected != id || s.Paired != tc.paired || o.delayMs.Load() != 700 || (s.Error != "") != tc.failed {
			t.Fatal(s)
		}
		want := []string{"prepare"}
		if tc.stored {
			want = []string{"load " + id, "prepare"}
		}
		if !slices.Equal(vault.calls, want) {
			t.Fatal(vault.calls)
		}
	}
}
