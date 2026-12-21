package main

import (
	"errors"
	"slices"
	"testing"
	"time"
)

func awaitOutputs(t *testing.T, o *outputRoutes) *outputSnapshot {
	t.Helper()
	for until := time.Now().Add(3 * time.Second); time.Now().Before(until); {
		if s := o.take(); s != nil && !s.Busy {
			return s
		}
		time.Sleep(time.Millisecond)
	}
	t.Fatal("output request did not complete")
	return nil
}

func TestRouteDiscovery(t *testing.T) {
	o := &outputRoutes{}
	gate := make(chan struct{})
	o.scan(func() ([]outputDevice, error) {
		<-gate
		return []outputDevice{{"test", "Speaker"}}, nil
	})
	s := o.take()
	if s == nil || !s.Busy || s.Devices == nil || o.take() != nil {
		t.Fatal("missing or repeated scan state")
	}
	o.scan(func() ([]outputDevice, error) { t.Error("overlapping scan"); return nil, nil })
	close(gate)
	if s = awaitOutputs(t, o); len(s.Devices) != 1 || s.Error != "" {
		t.Fatal(s)
	}
	id := "test"
	if o.choose(&id, false) || o.take().Selected != id {
		t.Fatal("idle selection started playback")
	}
	o.scan(func() ([]outputDevice, error) { return nil, errors.New("private device name") })
	if s = awaitOutputs(t, o); s.Error == "" || s.Error == "private device name" || len(s.Devices) != 1 || s.Selected != id {
		t.Fatal(s)
	}
	unknown := "unknown"
	for _, invalid := range []*string{nil, &unknown} {
		if o.choose(invalid, true) {
			t.Fatal("accepted invalid output")
		}
		if s = o.take(); s.Error == "" || s.Selected != id {
			t.Fatal(s)
		}
	}
	o.scan(func() ([]outputDevice, error) { return nil, nil })
	if s = awaitOutputs(t, o); len(s.Devices) != 0 || s.Selected != id {
		t.Fatal("refresh changed selection")
	}
	id = ""
	if o.choose(&id, false) || o.take().Selected != "" {
		t.Fatal("cannot return to default")
	}
}

func TestSavedOutputAfterLoss(t *testing.T) {
	o := &outputRoutes{selected: "lost"}
	o.interrupted()
	o.scan(func() ([]outputDevice, error) { return []outputDevice{{"other", "Speaker"}}, nil })
	if s := awaitOutputs(t, o); s.Error != "" || s.Selected != "lost" || !o.unavailable {
		t.Fatal("device loss masked a successful search or changed the selection", s)
	}
	id := "other"
	if !o.chooseWithDelay(&id, true, 900) || o.open(func(string) error { return nil }) != nil {
		t.Fatal("could not switch to the available speaker")
	}
	if s := o.take(); s.Selected != id || o.unavailable || o.delayMs.Load() != 900 {
		t.Fatal(s)
	}
}

func TestRouteSwitchAndRecovery(t *testing.T) {
	id := "test"
	o := &outputRoutes{devices: []outputDevice{{id, "Speaker"}}}
	ok := func(string) error { return nil }
	fail := func(string) error { return errors.New("unavailable") }
	if !o.choose(&id, true) || !o.take().Busy {
		t.Fatal("no pending switch")
	}
	var attempts []string
	err := o.open(func(target string) error {
		attempts = append(attempts, target)
		if target == id {
			return fail(target)
		}
		return nil
	})
	if err != nil || !slices.Equal(attempts, []string{id, ""}) {
		t.Fatal(attempts, err)
	}
	if s := o.take(); s.Busy || s.Selected != "" || s.Error == "" {
		t.Fatal(s)
	}
	if !o.choose(&id, true) || o.open(ok) != nil || o.take().Selected != id {
		t.Fatal("switch failed")
	}
	if o.choose(&id, true) {
		t.Fatal("redundant switch")
	}
	if err := o.open(fail); err == nil {
		t.Fatal("lost device silently rerouted")
	}
	if s := o.take(); s.Error == "" || s.Selected != id || s.Busy {
		t.Fatal(s)
	}
	if err := o.open(ok); err != nil {
		t.Fatal(err)
	}
	if s := o.take(); s.Error != "" || s.Selected != id {
		t.Fatal(s)
	}
	// A tune or stop can join the supervisor before it consumes a refresh.
	system := ""
	if !o.choose(&system, true) {
		t.Fatal("switch not queued")
	}
	o.stopped()
	if s := o.take(); s.Busy || s.Selected != "" {
		t.Fatal(s)
	}
}

func TestRouteChangeDuringOpen(t *testing.T) {
	o := &outputRoutes{devices: []outputDevice{{"test", "Speaker"}}}
	id := "test"
	if err := o.open(func(string) error {
		if !o.choose(&id, true) {
			t.Fatal("blocked selection")
		}
		return nil
	}); err != nil {
		t.Fatal(err)
	}
	if s := o.take(); !s.Busy || s.Selected != "" {
		t.Fatal("old open acknowledged later choice")
	}
	if err := o.open(func(target string) error {
		if target != id {
			t.Fatal(target)
		}
		return nil
	}); err != nil {
		t.Fatal(err)
	}
	if s := o.take(); s.Busy || s.Selected != id {
		t.Fatal(s)
	}
}
