package main

// #include <stdlib.h>
import "C"

import (
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"strings"
	"unicode"
	"unicode/utf8"

	"github.com/gen2brain/malgo"
)

const nullBackend = malgo.BackendNull + 1

type outputDevice struct {
	ID   string `json:"id"`
	Name string `json:"name"`
}

// malgo doesn't expose the chosen backend. Try the configured backends in
// order so an ID is always scoped to the backend that produced it.
func (p *player) outputContext() (*malgo.AllocatedContext, malgo.Backend, error) {
	for _, backend := range p.backends {
		ctx, err := malgo.InitContext([]malgo.Backend{backend}, malgo.ContextConfig{}, nil)
		if err == nil {
			return ctx, backend, nil
		}
	}
	return nil, 0, errors.New("could not initialize audio output")
}

func freeOutputContext(ctx *malgo.AllocatedContext) {
	_ = ctx.Uninit()
	ctx.Free()
}

func (p *player) listOutputs() ([]outputDevice, error) {
	// Never borrow the supervisor's context. It may be closed at any time.
	ctx, backend, err := p.outputContext()
	if err != nil {
		return nil, err
	}
	defer freeOutputContext(ctx)
	rows, _, err := discoverOutputs(ctx, backend, "")
	return rows, err
}

func discoverOutputs(ctx *malgo.AllocatedContext, backend malgo.Backend, selected string) ([]outputDevice, *malgo.DeviceID, error) {
	infos, err := ctx.Devices(malgo.Playback)
	if err != nil {
		return nil, nil, errors.New("could not enumerate audio outputs")
	}
	list := newOutputList()
	for _, info := range infos {
		list.add(backend, info.ID, info.Name())
	}
	return list.rows, list.ids[selected], nil
}

type outputList struct {
	rows []outputDevice
	ids  map[string]*malgo.DeviceID
}

func newOutputList() outputList {
	return outputList{rows: []outputDevice{}, ids: make(map[string]*malgo.DeviceID)}
}

func (l *outputList) add(backend malgo.Backend, native malgo.DeviceID, name string) {
	if len(l.rows) >= 32 {
		return
	}
	// miniaudio zero-initializes the device ID union and compares all bytes.
	sum := sha256.Sum256(append([]byte{byte(backend)}, native[:]...))
	id := hex.EncodeToString(sum[:16])
	if backend == nullBackend {
		id, name = "silent", "Silent test output"
	} else if backend != malgo.BackendWinmm && native == (malgo.DeviceID{}) {
		return // DirectSound's default alias is all zeros. WinMM device 0 is real.
	} else if backend == malgo.BackendAlsa && strings.HasPrefix(string(native[:]), "default\x00") {
		return // ALSA's default alias follows the system route.
	}
	if l.ids[id] != nil {
		return
	}
	name = cleanOutputName(name)
	if name == "" {
		return
	}
	l.ids[id] = &native
	l.rows = append(l.rows, outputDevice{id, name})
}

func cleanOutputName(name string) string {
	var b strings.Builder
	for _, r := range strings.TrimSpace(name) {
		if unicode.IsControl(r) || unicode.Is(unicode.Cf, r) || unicode.IsSpace(r) {
			r = ' '
		}
		if b.Len()+utf8.RuneLen(r) > 128 {
			break
		}
		b.WriteRune(r)
	}
	return strings.TrimSpace(b.String())
}

func initPlayback(ctx malgo.Context, config malgo.DeviceConfig, native *malgo.DeviceID, cb malgo.DeviceCallbacks) (*malgo.Device, error) {
	if native != nil {
		// Pointer uses C.CBytes. ma_device_init copies the entire union into
		// the device, so release our C allocation on both success and failure.
		config.Playback.DeviceID = native.Pointer()
		defer C.free(config.Playback.DeviceID)
	}
	return malgo.InitDevice(ctx, config, cb)
}
