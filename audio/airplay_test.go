package main

import (
	"bytes"
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"strings"
	"testing"
	"time"

	"github.com/joega/a-sports-app/audio/internal/airplay"
	"github.com/joega/a-sports-app/audio/internal/relay"
)

func TestAirplayVerification(t *testing.T) {
	const id = "airplay-0123456789abcdef0123456789abcdef"
	for _, action := range []string{"success", "cancel", "wrong", "stop", "timeout", "missing"} {
		t.Run(action, func(t *testing.T) {
			r, err := newRadio(true)
			if err != nil {
				t.Fatal(err)
			}
			defer r.close()
			o := r.routeState()
			r.apply(request{Op: "airplayOutputs"})
			if s := o.take(); s.Busy || s.Error == "" {
				t.Fatal("silent helper must not scan")
			}
			o.airplayDevices = []relay.Device{{ID: id, Name: "Test", AirPlayInfo: "private-info"}}
			o.selected = "silent"
			finished := make(chan struct{})
			r.prepareAirplay = func(ctx context.Context, d relay.Device, prompt func() string) error {
				defer close(finished)
				if action == "timeout" {
					return context.DeadlineExceeded
				}
				if action == "missing" {
					return airplay.ErrRuntime
				}
				switch prompt() {
				case "0123":
					return nil
				case "":
					return context.Canceled
				default:
					return airplay.ErrPair
				}
			}
			target := id
			r.apply(request{Op: "output", OutputID: &target})
			wait := func(pairing bool) *outputSnapshot {
				t.Helper()
				for until := time.Now().Add(2 * time.Second); time.Now().Before(until); {
					r.tick()
					if s := o.take(); s != nil {
						data, _ := json.Marshal(s)
						if bytes.Contains(data, []byte("private-info")) {
							t.Fatal("exposed receiver metadata")
						}
						if pairing && s.Pairing == id && s.Busy && s.Selected == "silent" || !pairing && !s.Busy {
							return s
						}
					}
					time.Sleep(time.Millisecond)
				}
				t.Fatal("verification never settled")
				return nil
			}
			if action != "timeout" && action != "missing" {
				wait(true)
				answer := func(target, pin string) *outputSnapshot {
					t.Helper()
					r.apply(request{Op: "pairAirplay", OutputID: &target, PIN: &pin})
					s := o.take()
					data, _ := json.Marshal(s)
					if s == nil || strings.Contains(string(data), `"pin"`) {
						t.Fatal("invalid verification response")
					}
					return s
				}
				if answer("unrelated", "0123").Pairing != id || answer(id, "1a34").Pairing != id {
					t.Fatal("accepted stale or invalid input")
				}
				if action == "stop" {
					r.apply(request{Op: "stop"})
				} else {
					pin := map[string]string{"success": "0123", "wrong": "9999", "cancel": ""}[action]
					if answer(id, pin).Pairing != "" {
						t.Fatal("prompt not dismissed")
					}
				}
			}
			s := wait(false)
			want := "silent"
			if action == "success" {
				want = id
			}
			problem := action == "timeout" || action == "wrong" || action == "missing"
			if s.Selected != want || s.Pairing != "" || (s.Error != "") != problem || r.manager != nil {
				t.Fatal(s)
			}
			select {
			case <-finished:
			case <-time.After(time.Second):
				t.Fatal("verification still running")
			}
		})
	}
}

func TestAirplayPCM(t *testing.T) {
	ctx, cancel := context.WithCancel(t.Context())
	defer cancel()
	var out bytes.Buffer
	n := 0
	err := airplayStream(func(buf, _ []byte, frames uint32) {
		n++
		for i := 0; i < len(buf); i += 4 {
			binary.LittleEndian.PutUint16(buf[i:], 0x1234)
			binary.LittleEndian.PutUint16(buf[i+2:], 0xfedc)
		}
		if n == 5 {
			cancel()
		}
	})(ctx, &out)
	if !errors.Is(err, context.Canceled) || n < 5 || !bytes.Equal(out.Bytes(), bytes.Repeat([]byte{0x12, 0x34, 0xfe, 0xdc}, 441*n)) {
		t.Fatal("unexpected stereo mix", n, out.Len(), err)
	}
}

func TestAirplayCapacity(t *testing.T) {
	o := outputRoutes{}
	for i := 0; i < 16; i++ {
		id := string(rune('a' + i))
		o.devices = append(o.devices, outputDevice{ID: "local-" + id})
		o.receivers = append(o.receivers, relay.Device{ID: "cast-" + id})
		o.rooms = append(o.rooms, relay.Device{ID: "sonos-" + id})
		o.airplayDevices = append(o.airplayDevices, relay.Device{ID: "airplay-" + id})
	}
	o.selected = "airplay-p"
	if rows := o.visible(); len(rows) != 32 || rows[23].ID != o.selected || !strings.HasPrefix(rows[24].ID, "local-") {
		t.Fatal(rows)
	}
}
