package main

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"runtime/debug"
	"strings"
	"time"

	"github.com/joega/a-sports-app/audio/internal/airplay"
	"github.com/joega/a-sports-app/audio/internal/cast"
	"github.com/joega/a-sports-app/audio/internal/sonos"
)

var errStationUnavailable = errors.New("Station unavailable. Try again.")

type LiveFields struct {
	RetryAttempt       int    `json:"retryAttempt,omitempty"`
	RetryLimit         int    `json:"retryLimit,omitempty"`
	StationUnavailable bool   `json:"stationUnavailable,omitempty"`
	Syncing            bool   `json:"syncing,omitempty"`
	Metadata           string `json:"metadata"`
	Rewind             int    `json:"rewindMinutes"`
	Station            string `json:"stationId"`
	Generation         uint64 `json:"generation"`
	State              string `json:"state"`
}

type radio struct {
	reclaimAt                           time.Time
	vault                               airplayVault
	startCast, startSonos, startAirplay networkStart
	prepareAirplay                      airplayPrepare
	verification                        *verification
	override                            func([]byte) bool
	rewind                              int
	output                              *player
	station                             string
	generation                          uint64
	failure                             error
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
	return &radio{output: output, rewind: 30, startCast: cast.Start, startSonos: sonos.Start,
		startAirplay: client.Start, prepareAirplay: client.Prepare, vault: client}, nil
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
			h.goLiveLocked()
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
	case "rememberAirplay", "forgetAirplay":
		r.manageAirplay(c)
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
	case "syncDelay", "output":
		if c.DelayMs < 0 || c.DelayMs > maxSyncDelayMs || c.DelayMs%100 != 0 {
			return errors.New("invalid delayMs")
		}
		if c.Op == "syncDelay" {
			o := r.routeState()
			o.mu.Lock()
			if !o.switching && c.OutputID != nil && *c.OutputID == o.selected {
				o.delayMs.Store(int32(c.DelayMs))
				if r.history != nil {
					r.history.setSyncDelay(c.DelayMs)
				}
			}
			o.mu.Unlock()
			return nil
		}
		if c.OutputID != nil && strings.HasPrefix(*c.OutputID, "airplay-") {
			r.verifyAirplay(*c.OutputID, c.Stored, c.DelayMs)
			return nil
		}
		if r.output.routes.chooseWithDelay(c.OutputID, r.manager != nil, c.DelayMs) {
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
	case "retryStream":
		// Ignore a click superseded by Stop, a retune or a successful read.
		if h := r.history; h != nil && c.Generation == r.generation {
			h.mu.Lock()
			if h.interrupted && !h.failed {
				select {
				case h.retry <- struct{}{}:
				default:
				}
			}
			h.mu.Unlock()
		}
		return nil
	case "tune":
		addr, err := r.tuneAddress(c)
		if err != nil {
			return err
		}
		r.reclaimAt = time.Time{}
		r.close()
		r.station, r.generation, r.failure = c.Station, c.Generation, nil
		h, err := newHistoryPlayer(Seconds)
		if err != nil {
			r.failure = errors.New("Could not initialize audio rewind. Try again.")
			return nil
		}
		// A private unlinked file, or a bounded memory ring on storage failure.
		h.configureRewind(r.rewind)
		h.setSyncDelay(int(r.routeState().delayMs.Load()))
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
		release := c.Op == "stop" && r.history != nil
		r.close()
		if release {
			r.reclaimAt = time.Now().Add(5 * time.Second)
		}
		r.station, r.failure = "", nil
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
		target := h.first() + int64(*c.Position)*Rate/1000
		if !h.paused && target > h.cursor {
			// A forward skip to the edge can otherwise starve the very
			// next callback. Preserve the Go Live reserve without moving
			// backwards or discarding the temporary pause history.
			target = min(target, max(h.cursor, h.liveTargetLocked()))
		}
		h.seekLocked(target)
	case "live":
		h.goLiveLocked()
		h.paused = false
		h.liveOnly = r.rewind == 0
		if h.liveOnly {
			h.floor = h.cursor
		}
	default:
		return errors.New("unknown operation")
	}
	return nil
}

// The command loop owns this deadline. A retune cancels it, so the
// collector never runs on a decoder or device callback and quick switches
// can reuse the previous stream's pages.
func (r *radio) reclaimDue(now time.Time) bool {
	if r.reclaimAt.IsZero() || now.Before(r.reclaimAt) {
		return false
	}
	r.reclaimAt = time.Time{}
	return r.history == nil && r.manager == nil && r.verification == nil
}

// Device generations are independent of the station generation. Reopening an
// output must preserve the stream, cursor, volume and any pause in progress.
func (r *radio) tick() (bool, error) {
	r.finishVerification()
	if !r.reclaimAt.IsZero() && r.reclaimDue(time.Now()) {
		debug.FreeOSMemory()
	}
	h := r.history
	if h == nil {
		return false, nil
	}
	h.mu.Lock()
	ready := h.end >= startupFrames && !h.paused
	failed := h.failed
	h.mu.Unlock()
	if failed {
		r.failure = errStationUnavailable
		r.close()
	} else if ready && r.manager == nil {
		r.startOutput()
	}
	return true, nil
}

func (r *radio) startOutput() {
	h := r.history
	// Only the render loop reads this copy. A failed handoff keeps the old offset.
	lastDelay := int32(-1)
	r.manager = superviseOutput(context.Background(), func(out []byte) {
		if r.override != nil && r.override(out) {
			return
		}
		if h != nil {
			if r.output.routes.delayMs.Load() != lastDelay {
				// Read again under the same lock as a concurrent delay edit.
				// Applying a stale shorter delay could skip audio permanently.
				h.mu.Lock()
				lastDelay = r.output.routes.delayMs.Load()
				h.setSyncDelayLocked(int(lastDelay))
				h.mu.Unlock()
			}
			h.Render(out)
		} else {
			clear(out)
		}
	}, r.output.radioOpener(r.startCast, r.startSonos, r.startAirplay), time.Second)
}

func (r *radio) nextReply(id uint64, err error, outputs *outputSnapshot, gate *progressGate) (reply, bool) {
	return r.finishSnapshot(r.baseSnapshot(id, err, outputs), gate)
}

func (r *radio) baseSnapshot(id uint64, err error, outputs *outputSnapshot) reply {
	s := reply{
		LiveFields: &LiveFields{Rewind: r.rewind, Station: r.station, Generation: r.generation, State: "idle"},
		Version:    version, ID: id, OK: err == nil,
		Volume: r.output.volume, Output: outputs,
	}
	if r.failure != nil {
		s.State = "error"
		s.Error = r.failure.Error()
		s.StationUnavailable = errors.Is(r.failure, errStationUnavailable)
	}
	if err != nil {
		s.Error = err.Error()
	}
	return s
}

// Decide whether to publish while the timeline is locked, so the cursor,
// duration and waveform always describe the same history window.
func (r *radio) finishSnapshot(s reply, gate *progressGate) (reply, bool) {
	// A hidden window still needs its timeline and recorder events. Skip
	// scanning the rewind ring under the render lock until the next command.
	s.PeaksDeferred = gate.deferPeaks && s.ID == 0
	var bins [peakCount]uint16
	if h := r.history; h != nil {
		h.mu.Lock()
		r.liveState(&s, h)
		send := gate.send(s)
		if send && !s.PeaksDeferred && !h.liveOnly {
			h.waveform(bins[:])
		}
		h.mu.Unlock()
		if !send {
			return reply{}, false
		}
	} else if !gate.send(s) {
		return reply{}, false
	}
	if s.PeaksDeferred {
		return s, true
	}
	s.Peaks = make([]float64, peakCount)
	for i, v := range bins {
		s.Peaks[i] = float64(v) / 32768
	}
	return s, true
}

func (r *radio) liveState(s *reply, h *Player) {
	s.Metadata = h.title
	if h.interrupted && !h.failed {
		s.RetryAttempt, s.RetryLimit = h.retryAttempt, h.retryLimit
		s.StationUnavailable = h.retryLimit > 0 && h.retryAttempt == 0
	}
	ready := r.manager != nil && r.manager.ready.Load() && !h.paused
	s.Syncing = ready && h.holdingSyncDelayLocked()
	if s.dvrFields != nil && s.SavedID != "" {
		return // The saved deck owns the playhead and transport state.
	}
	if !h.liveOnly {
		s.Position = int((h.cursor - h.first()) * 1000 / Rate)
		s.Duration = int((h.end - h.first()) * 1000 / Rate)
	}
	s.Playing = ready && !s.Syncing && !h.rebuffering && h.cursor < h.end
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
}
