package main

import (
	"regexp"
	"slices"
	"strings"
	"testing"
	"time"
	"unicode/utf8"

	"github.com/gen2brain/malgo"
)

func TestOutputList(t *testing.T) {
	var native malgo.DeviceID
	copy(native[:], "native-identifier")
	list := newOutputList()
	list.add(malgo.BackendPulseaudio, native, "  Speaker\nOne  ")
	list.add(malgo.BackendPulseaudio, native, "duplicate")
	list.add(malgo.BackendAlsa, native, "Speaker One")
	if len(list.rows) != 2 || list.rows[0].ID == list.rows[1].ID {
		t.Fatal(list.rows)
	}
	opaque := regexp.MustCompile("^[0-9a-f]{32}$")
	for _, row := range list.rows {
		if !opaque.MatchString(row.ID) || row.Name != "Speaker One" || *list.ids[row.ID] != native {
			t.Fatal(row)
		}
	}
	again := newOutputList()
	again.add(malgo.BackendPulseaudio, native, "renamed")
	if again.rows[0].ID != list.rows[0].ID {
		t.Fatal("renaming changed ID")
	}
	var alias malgo.DeviceID
	copy(alias[:], "default")
	list.add(malgo.BackendAlsa, alias, "Default")
	list.add(malgo.BackendDsound, malgo.DeviceID{}, "Primary Sound Driver")
	list.add(malgo.BackendWasapi, native, "\x00\u202e")
	if len(list.rows) != 2 {
		t.Fatal(list.rows)
	}
	for i := range 40 {
		list.add(malgo.BackendWinmm, malgo.DeviceID{byte(i)}, "Windows")
	}
	if len(list.rows) != 32 || len(list.ids) != 32 || list.ids[""] != nil || *list.ids[list.rows[2].ID] != (malgo.DeviceID{}) {
		t.Fatal(list.rows)
	}
}

func TestOutputNames(t *testing.T) {
	for raw, want := range map[string]string{
		" \xff\x00x\u202eY\t":          "� x Y",
		strings.Repeat("x", 127) + "é": strings.Repeat("x", 127),
		strings.Repeat("é", 65):        strings.Repeat("é", 64),
	} {
		if got := cleanOutputName(raw); got != want || !utf8.ValidString(got) {
			t.Errorf("got %q, want %q", got, want)
		}
	}
}

func TestSelectedNullOutput(t *testing.T) {
	p, err := newOutput(true)
	if err != nil {
		t.Fatal(err)
	}
	p.rate = 48000
	defer p.pause()
	want := []outputDevice{{"silent", "Silent test output"}}
	rendered := make(chan struct{}, 1)
	cb := malgo.DeviceCallbacks{Data: func(out, _ []byte, _ uint32) {
		clear(out)
		select {
		case rendered <- struct{}{}:
		default:
		}
	}}
	if err := p.openOutput("missing", cb); err == nil || p.device != nil || p.context != nil {
		t.Fatal("unknown ID opened a device")
	}
	if err := p.openOutput("silent", cb); err != nil {
		t.Fatal(err)
	}
	device := p.device
	if err := p.openOutput("missing", cb); err == nil || p.device != device || !device.IsStarted() {
		t.Fatal("unknown ID replaced active device")
	}
	select {
	case <-rendered:
	case <-time.After(2 * time.Second):
		t.Fatal("selected device did not render")
	}

	// Exercise discovery independently from device teardown and replacement.
	done := make(chan struct{})
	go func() {
		defer close(done)
		for range 8 {
			if got, err := p.listOutputs(); err != nil || !slices.Equal(got, want) {
				t.Error(got, err)
				return
			}
		}
	}()
	for _, id := range []string{"", "silent", ""} {
		if err := p.openOutput(id, cb); err != nil {
			t.Error(err)
			break
		}
	}
	<-done
}
