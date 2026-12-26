// A private child of A Sports App. Standard output is the protocol only.
package main

import (
	"bufio"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"log"
	"os"
	"time"
)

const (
	version    = 1
	maxMessage = 64 * 1024
)

type request struct {
	Background *bool           `json:"background,omitempty"`
	DeferPeaks bool            `json:"deferPeaks,omitempty"`
	DelayMs    int             `json:"delayMs,omitempty"`
	Stored     bool            `json:"stored,omitempty"`
	PIN        *string         `json:"pin,omitempty"`
	OutputID   *string         `json:"outputId,omitempty"`
	DVR        *libraryRequest `json:"dvr,omitempty"`
	StreamURL  string          `json:"streamUrl,omitempty"`
	Rewind     *int            `json:"rewindMinutes"`
	Station    string          `json:"stationId,omitempty"`
	Generation uint64          `json:"generation,omitempty"`
	Version    int             `json:"v"`
	ID         uint64          `json:"id"`
	Op         string          `json:"op"`
	Position   *int            `json:"positionMs"`
	Volume     *float64        `json:"volume"`
}

type reply struct {
	Output *outputSnapshot `json:"output,omitempty"`
	*dvrFields
	*LiveFields
	Version       int       `json:"v"`
	ID            uint64    `json:"id"`
	OK            bool      `json:"ok"`
	Error         string    `json:"error,omitempty"`
	Playing       bool      `json:"playing"`
	Position      int       `json:"positionMs"`
	Duration      int       `json:"durationMs"`
	Volume        float64   `json:"volume"`
	Peaks         []float64 `json:"peaks"`
	PeaksDeferred bool      `json:"peaksDeferred,omitempty"`
}

func (p *player) nextReply(id uint64, err error, outputs *outputSnapshot, _ *progressGate) (reply, bool) {
	p.mu.Lock()
	defer p.mu.Unlock()
	r := reply{
		Version: version, ID: id, OK: err == nil, Output: outputs,
		Playing: p.device != nil, Position: p.frame * 1000 / p.rate,
		Duration: p.durationMs(), Volume: p.volume, Peaks: p.peaks,
	}
	if err != nil {
		r.Error = err.Error()
	}
	return r, true
}

func (p *player) apply(cmd request) error {
	switch cmd.Op {
	case "hello": // snapshot only
	case "outputs":
		p.routes.scan(p.listOutputs)
	case "output":
		if p.routes.choose(cmd.OutputID, p.device != nil) {
			p.pause()
			p.playRouted()
		}
	case "play":
		p.playRouted()
	case "pause":
		p.pause()
	case "stop", "quit":
		p.pause()
		p.seek(0)
	case "seek":
		if cmd.Position == nil || *cmd.Position < 0 || *cmd.Position > p.durationMs() {
			return errors.New("invalid positionMs")
		}
		p.seek(*cmd.Position)
	case "volume":
		if cmd.Volume == nil || *cmd.Volume < 0 || *cmd.Volume > 1 {
			return errors.New("invalid volume")
		}
		p.mu.Lock()
		p.volume = *cmd.Volume
		p.mu.Unlock()
	default:
		return errors.New("unknown operation")
	}
	return nil
}

type controller interface {
	routeState() *outputRoutes
	apply(request) error
	nextReply(uint64, error, *outputSnapshot, *progressGate) (reply, bool)
	close()
	tick() (bool, error)
}

func (p *player) close() { p.pause() }
func (p *player) tick() (bool, error) {
	if p.device == nil {
		return false, nil
	}
	if !p.device.IsStarted() {
		p.pause()
		p.routes.interrupted()
		return true, nil
	}
	return true, nil
}

// Only coalesce routine progress. Keep checking the device, decoder, and
// recorder every 100 ms, and never retain a library snapshot or a clip here.
type progressGate struct {
	previous        LiveFields
	interval, ticks int
	previewing      bool
	deferPeaks      bool
}

func (g *progressGate) send(frame reply) bool {
	if frame.LiveFields == nil || g.interval == 0 {
		return true
	}
	urgent := frame.ID != 0 || !frame.OK || frame.Output != nil || *frame.LiveFields != g.previous
	if frame.dvrFields != nil {
		urgent = urgent || frame.Library != nil || frame.Result != nil || frame.Previewing != g.previewing
		g.previewing = frame.Previewing
		// Keep the visible editor and saved playhead at their original rate.
		if g.interval == 2 && (frame.Previewing || frame.SavedID != "") {
			urgent = true
		}
	}
	interval := g.interval
	// Steady Live only has no moving playhead. Keep the desktop heartbeat
	// but wake Qt immediately for metadata, pause, recovery or DVR events.
	if interval == 2 && frame.Rewind == 0 && frame.Duration == 0 && frame.State == "playing" {
		interval = 10
	}
	g.ticks++
	if !urgent && g.ticks < interval {
		return false
	}
	g.previous, g.ticks = *frame.LiveFields, 0
	return true
}

func serve(p controller, in io.Reader, out io.Writer) error {
	defer p.close()
	// Only the command loop writes responses. A stalled consumer cannot
	// grow an event queue, and the realtime callback never waits on I/O.
	lines := make(chan []byte)
	done := make(chan struct{})
	defer close(done)
	var readErr error
	go func() {
		defer close(lines)
		scanner := bufio.NewScanner(in)
		scanner.Buffer(nil, maxMessage)
		for scanner.Scan() {
			select {
			case lines <- []byte(scanner.Text()):
			case <-done:
				return
			}
		}
		readErr = scanner.Err()
	}()
	enc := json.NewEncoder(out)
	ticker := time.NewTicker(100 * time.Millisecond)
	defer ticker.Stop()
	var progress progressGate
	var lastID uint64
	ready := false
	for {
		var cmd request
		var err error
		var outputs *outputSnapshot
		select {
		case line, ok := <-lines:
			if !ok {
				return readErr
			}
			switch {
			case json.Unmarshal(line, &cmd) != nil:
				err = errors.New("invalid JSON request")
			case cmd.Version != version:
				err = errors.New("unsupported protocol version")
			case cmd.ID <= lastID || cmd.ID > 1<<53-1:
				err = errors.New("expected increasing positive request ID")
			case !ready && cmd.Op != "hello":
				err = errors.New("hello required")
			default:
				lastID = cmd.ID
				ready = true
				err = p.apply(cmd)
				if err == nil && cmd.Op == "hello" && cmd.Background != nil {
					progress.interval = 2
					progress.deferPeaks = *cmd.Background && cmd.DeferPeaks
					if *cmd.Background {
						progress.interval = 10
					}
				}
			}
		case <-ticker.C:
			// A first render can delay Qt's hello. Keep the initial library
			// snapshot for that reply, never emit unsolicited frames before it.
			if !ready {
				continue
			}
			var active bool
			active, err = p.tick()
			outputs = p.routeState().take()
			if !active && outputs == nil {
				continue
			}
		}
		if cmd.ID != 0 {
			outputs = p.routeState().take()
		}
		frame, send := p.nextReply(cmd.ID, err, outputs, &progress)
		if !send {
			continue
		}
		if writeErr := enc.Encode(frame); writeErr != nil {
			return writeErr
		}
		if err == nil && cmd.Op == "quit" {
			return nil
		}
	}
}

func main() {
	if len(os.Args) > 1 && os.Args[1] == "--app-update" {
		updateCommand(os.Args[2:])
		return
	}
	silent := flag.Bool("null-output", false, "Use a silent audio output for testing")
	live := flag.Bool("live", false, "Enable radio streaming")
	library := flag.String("library", "", "Absolute directory for the live recorder and scheduler")
	recorder := flag.Bool("recorder", false, "Run the opted-in login recorder without playback")
	migrate := flag.Bool("migration", false, "Inspect or copy an offline recording library")
	check := flag.Bool("check-station", false, "Check one station from stdin without playback")
	flag.Parse()
	if *check {
		// Even transport diagnostics can include private station details.
		log.SetOutput(io.Discard)
		result := stationCheckResult{Status: "invalid"}
		if flag.NFlag() == 1 && flag.NArg() == 0 {
			result = checkStation(os.Stdin, 7*time.Second)
		}
		json.NewEncoder(os.Stdout).Encode(result)
		return
	}
	if *recorder {
		if err := runRecorder(*library); err != nil {
			fmt.Fprintln(os.Stderr, "Recorder:", err)
			os.Exit(1)
		}
		return
	}
	if *migrate {
		migrationCommand()
		return
	}
	var p controller
	var err error
	if *live {
		var r *radio
		r, err = newRadio(*silent)
		p = r
		if err == nil && *library != "" {
			p = openDVR(r, *library)
		}
	} else {
		p, err = newPlayer(*silent)
	}
	if err == nil {
		err = serve(p, os.Stdin, os.Stdout)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "Audio helper:", err)
		os.Exit(1)
	}
}
