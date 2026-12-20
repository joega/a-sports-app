package main

import (
	"context"
	"errors"
	"net"
	"net/url"
	"os"
	"path/filepath"
	"sync/atomic"
	"time"
)

type LiveFields struct {
	Station    string `json:"stationId"`
	Generation uint64 `json:"generation"`
	State      string `json:"state"`
}

// Station identities and redirects from Yakker's stations.json at d1449db.
// No URL is accepted over the pipe. Local test servers can replace either feed.
func stationURL(id string) (string, error) {
	var addr, key string
	switch id {
	case "weei-fm":
		key = "A_SPORTS_APP_WEEI_URL"
		addr = "https://live.amperwave.net/manifest/audacy-weeifmaac-imc"
	case "wbz-fm":
		key = "A_SPORTS_APP_WBZ_URL"
		addr = "https://playerservices.streamtheworld.com/api/livestream-redirect/WBZFMAAC.aac"
	default:
		return "", errors.New("unknown station")
	}
	if local, ok := os.LookupEnv(key); ok {
		u, err := url.Parse(local)
		if err != nil || u.Scheme != "http" || !net.ParseIP(u.Hostname()).IsLoopback() || u.User != nil {
			return "", errors.New("invalid local stream")
		}
		return local, nil
	}
	return addr, nil
}

type radio struct {
	output       *player
	station      string
	generation   uint64
	failure      string
	history      *Player
	cancel       context.CancelFunc
	done         chan struct{}
	active       atomic.Bool
	lastCallback time.Time
}

func newRadio(silent bool) (*radio, error) {
	output, err := newOutput(silent)
	if err != nil {
		return nil, err
	}
	output.rate = Rate
	return &radio{output: output}, nil
}

func (r *radio) close() {
	if r.history == nil {
		return
	}
	r.cancel()
	r.output.pause()
	<-r.done
	r.history.Close()
	r.history = nil
	r.active.Store(false)
}

func (r *radio) apply(c request) error {
	switch c.Op {
	case "hello":
		return nil
	case "tune":
		if c.Generation <= r.generation || c.Generation > 1<<53-1 {
			return errors.New("invalid generation")
		}
		addr, err := stationURL(c.Station)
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
		if cache, err := os.UserCacheDir(); err == nil {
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
	case "seek":
		if c.Position == nil || *c.Position < 0 || *c.Position > int((h.end-h.first())*1000/Rate) {
			return errors.New("invalid positionMs")
		}
		h.cursor = h.first() + int64(*c.Position)*Rate/1000
		h.warm()
	case "live":
		h.cursor = max(h.first(), h.end-Rate/8)
		h.paused = false
	default:
		return errors.New("unknown operation")
	}
	return nil
}

// Adapt Yakker's callback watchdog. A stopped driver may still report itself
// as started. Retire the generation and expose Retry without blocking the UI.
func (r *radio) tick() (bool, error) {
	h := r.history
	if h == nil {
		return false, nil
	}
	h.mu.Lock()
	ready := (h.end >= Rate/4 || h.failed && h.end > h.cursor) && !h.paused
	failed := h.failed && h.cursor == h.end
	h.mu.Unlock()
	switch {
	case failed:
		r.failure = "Station unavailable. Try again."
	case r.output.device != nil:
		if r.active.Swap(false) {
			r.lastCallback = time.Now()
		}
		if !r.output.device.IsStarted() || time.Since(r.lastCallback) > 3*time.Second {
			r.failure = "Audio device stopped. Check output and retry."
		}
	case ready:
		err := r.output.open(func(out, _ []byte, _ uint32) { r.active.Store(true); h.Render(out) })
		if err != nil {
			r.failure = "Could not open audio output. Check device and retry."
		}
		r.lastCallback = time.Now()
	}
	if r.failure != "" {
		r.close()
	}
	return true, nil
}

func (r *radio) snapshot(id uint64, err error) reply {
	s := reply{
		LiveFields: &LiveFields{Station: r.station, Generation: r.generation, State: "idle"},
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
	s.Position = int((h.cursor - h.first()) * 1000 / Rate)
	s.Duration = int((h.end - h.first()) * 1000 / Rate)
	s.Playing = r.output.device != nil && !h.paused && h.cursor < h.end
	switch {
	case h.paused:
		s.State = "paused"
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
