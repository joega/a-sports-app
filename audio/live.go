package main

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/joega/a-sports-app/audio/internal/airplay"
	"github.com/joega/a-sports-app/audio/internal/cast"
	"github.com/joega/a-sports-app/audio/internal/sonos"
)

type LiveFields struct {
	Metadata   string `json:"metadata"`
	Rewind     int    `json:"rewindMinutes"`
	Station    string `json:"stationId"`
	Generation uint64 `json:"generation"`
	State      string `json:"state"`
}

type radio struct {
	startCast, startSonos, startAirplay networkStart
	prepareAirplay                      airplayPrepare
	verification                        *verification
	override                            func([]byte) bool
	rewind                              int
	output                              *player
	station                             string
	generation                          uint64
	failure                             string
	history                             *Player
	cancel                              context.CancelFunc
	done                                chan struct{}
	manager                             *outputManager
}

func newRadio(silent bool) (*radio, error) {
	output, err := newOutput(silent)
	if err != nil {
		return nil, err
	}
	output.rate = Rate
	client := &airplay.Client{}
	return &radio{output: output, rewind: 30, startCast: cast.Start, startSonos: sonos.Start, startAirplay: client.Start, prepareAirplay: client.Prepare}, nil
}

func (r *radio) close() {
	r.cancelVerification()
	if r.history != nil {
		r.cancel()
	}
	if r.manager != nil {
		r.manager.close()
		r.manager = nil
		r.output.routes.stopped()
	}
	if r.history == nil {
		return
	}
	<-r.done
	r.history.Close()
	r.history = nil
}

// A logical limit over the same sparse ring lets us resize without
// stopping the producer, reopening the device or copying compressed pages.
func (h *Player) configureRewind(minutes int) {
	h.mu.Lock()
	defer h.mu.Unlock()
	h.liveOnly = minutes == 0 && !h.paused
	if minutes == 0 {
		minutes = 15 // Temporary history starting at Pause, until Go Live.
		if h.liveOnly {
			h.cursor = max(h.first(), h.end-Rate/8)
			h.rebuffering = false
		}
		h.floor = h.cursor
	}
	h.floor = h.first() // Growing the window cannot resurrect expired audio.
	h.capacity = int64(minutes) * 60 * Rate
	h.floor = h.first()
	h.cursor = max(h.cursor, h.floor)
}

func (r *radio) tuneAddress(c request) (string, error) {
	if c.Generation <= r.generation || c.Generation > 1<<53-1 {
		return "", errors.New("invalid generation")
	}
	return stationURL(c.Station, c.StreamURL)
}

func (r *radio) apply(c request) error {
	switch c.Op {
	case "hello":
		return nil
	case "pairAirplay":
		r.answerAirplay(c)
		return nil
	case "castOutputs", "sonosOutputs", "airplayOutputs":
		scan, discover := r.output.routes.scanCast, cast.Discover
		if c.Op == "airplayOutputs" {
			scan, discover = r.output.routes.scanAirplay, airplay.Discover
		} else if c.Op == "sonosOutputs" {
			scan, discover = r.output.routes.scanSonos, sonos.Discover
		}
		if len(r.output.backends) == 1 && r.output.backends[0] == nullBackend {
			discover = nil
		}
		scan(discover)
		return nil
	case "outputs":
		r.output.routes.scan(r.output.listOutputs)
		return nil
	case "output":
		if c.OutputID != nil && strings.HasPrefix(*c.OutputID, "airplay-") {
			r.verifyAirplay(*c.OutputID)
			return nil
		}
		if r.output.routes.choose(c.OutputID, r.manager != nil) {
			r.manager.refresh()
		}
		return nil
	case "rewind":
		if c.Rewind == nil {
			return errors.New("missing rewind duration")
		}
		switch *c.Rewind {
		case 0, 5, 15, 30:
		default:
			return errors.New("invalid rewind duration")
		}
		if r.rewind != *c.Rewind {
			r.rewind = *c.Rewind
			if r.history != nil {
				r.history.configureRewind(r.rewind)
			}
		}
		return nil
	case "tune":
		addr, err := r.tuneAddress(c)
		if err != nil {
			return err
		}
		r.close()
		r.station, r.generation, r.failure = c.Station, c.Generation, ""
		h, err := newHistoryPlayer(Seconds)
		if err != nil {
			r.failure = "Could not initialize audio rewind. Try again."
			return nil
		}
		// A private unlinked file, or a bounded memory ring on storage failure.
		h.configureRewind(r.rewind)
		if cache, err := os.UserCacheDir(); err == nil && r.rewind != 0 {
			_ = h.UseDiskHistory(filepath.Join(cache, "a-sports-app", "rewind"))
		}
		h.EnableWaveform()
		h.volume = r.output.volume
		r.history = h
		ctx, cancel := context.WithCancel(context.Background())
		r.cancel = cancel
		r.done = make(chan struct{})
		go func() {
			defer close(r.done)
			h.stream(ctx, addr, time.Second)
		}()
		return nil
	case "stop", "quit":
		r.close()
		r.station, r.failure = "", ""
		return nil
	case "volume":
		if err := r.output.apply(c); err != nil {
			return err
		}
		if r.history == nil {
			return nil
		}
	}
	h := r.history
	if h == nil {
		return errors.New("no station selected")
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	switch c.Op {
	case "volume":
		h.volume = r.output.volume
	case "play":
		h.paused = false
	case "pause":
		h.paused = true
		if h.liveOnly {
			h.floor = h.cursor
			h.liveOnly = false
		}
	case "seek":
		if h.liveOnly {
			return nil
		}
		if c.Position == nil || *c.Position < 0 || *c.Position > int((h.end-h.first())*1000/Rate) {
			return errors.New("invalid positionMs")
		}
		h.cursor = h.first() + int64(*c.Position)*Rate/1000
		h.rebuffering = false
		h.warm()
	case "live":
		h.cursor = max(h.first(), h.end-Rate/8)
		h.paused = false
		h.rebuffering = false
		h.liveOnly = r.rewind == 0
		if h.liveOnly {
			h.floor = h.cursor
		}
	default:
		return errors.New("unknown operation")
	}
	return nil
}

// Device generations are independent of the station generation. Reopening an
// output must preserve the stream, cursor, volume and any pause in progress.
func (r *radio) tick() (bool, error) {
	r.finishVerification()
	h := r.history
	if h == nil {
		return false, nil
	}
	h.mu.Lock()
	ready := h.end >= startupFrames && !h.paused
	failed := h.failed
	h.mu.Unlock()
	if failed {
		r.failure = "Station unavailable. Try again."
		r.close()
	} else if ready && r.manager == nil {
		r.startOutput()
	}
	return true, nil
}

func (r *radio) startOutput() {
	h := r.history
	r.manager = superviseOutput(context.Background(), func(out []byte) {
		if r.override != nil && r.override(out) {
			return
		}
		if h != nil {
			h.Render(out)
		} else {
			clear(out)
		}
	}, r.output.radioOpener(r.startCast, r.startSonos, r.startAirplay), time.Second)
}

func (r *radio) snapshot(id uint64, err error) reply {
	s := reply{
		LiveFields: &LiveFields{Rewind: r.rewind, Station: r.station, Generation: r.generation, State: "idle"},
		Version:    version, ID: id, OK: err == nil,
		Volume: r.output.volume, Peaks: make([]float64, peakCount),
	}
	if r.failure != "" {
		s.State = "error"
		s.Error = r.failure
	}
	if err != nil {
		s.Error = err.Error()
	}
	h := r.history
	if h == nil {
		return s
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	s.Metadata = h.title
	if !h.liveOnly {
		s.Position = int((h.cursor - h.first()) * 1000 / Rate)
		s.Duration = int((h.end - h.first()) * 1000 / Rate)
	}
	s.Playing = r.manager != nil && r.manager.ready.Load() && !h.paused && !h.rebuffering && h.cursor < h.end
	switch {
	case h.paused:
		s.State = "paused"
	case r.manager != nil && r.manager.recovering.Load():
		s.State = "recovering"
		s.Playing = false
	case h.interrupted:
		s.State = "interrupted"
	case s.Playing:
		s.State = "playing"
	case h.connected:
		s.State = "buffering"
	default:
		s.State = "connecting"
	}
	var bins [peakCount]uint16
	h.waveform(bins[:])
	for i, v := range bins {
		s.Peaks[i] = float64(v) / 32768
	}
	return s
}
