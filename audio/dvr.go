package main

import (
	"errors"
	"fmt"
	"math"
	"path/filepath"
	"strings"
	"time"
	_ "time/tzdata"

	"github.com/joega/a-sports-app/audio/internal/recording"
)

// Only a live session with an owned profile supplies --library. Recordings
// have their own capture jobs. Listening and preview share the output device.
type libraryRequest struct {
	OccurrenceKey                                          string `json:"occurrenceKey,omitempty"`
	Token, StopSource                                      string
	GameID, GameState, ObservedAt                          string
	Options                                                *recording.RecorderOptions
	Action, ID, Kind, Title, Path, BookmarkID, StationName string
	Revision                                               int64
	DurationMinutes                                        int
	PositionMs                                             *int
	FromMs, ToMs                                           int64
	Loop                                                   bool
	Speed                                                  float64
	Schedule                                               recording.Schedule
	Settings                                               recording.Settings
}
type libraryResult struct {
	Action  string `json:"action"`
	Error   string `json:"error,omitempty"`
	Path    string `json:"path,omitempty"`
	Preview any    `json:"preview,omitempty"`
	Cut     any    `json:"cut,omitempty"`
}
type dvrFields struct {
	Library    *librarySnapshot `json:"library,omitempty"`
	Result     *libraryResult   `json:"result,omitempty"`
	SavedID    string           `json:"savedId,omitempty"`
	SavedType  string           `json:"savedType,omitempty"`
	Speed      float64          `json:"speed,omitempty"`
	PreviewMs  int64            `json:"previewMs,omitempty"`
	Previewing bool             `json:"previewing,omitempty"`
}
type dvrSession struct {
	*radio
	store                recording.Store
	dir                  string
	managed              bool
	recordingActive      bool
	initError            error
	changed              bool
	result               *libraryResult
	nextScan, checkpoint time.Time
	saved, preview       Deck
	kind                 string
	frozen               *FrozenAudio
	clip                 recording.Clip
	exporting            <-chan error
}

func openDVR(r *radio, dir string) *dvrSession {
	d := &dvrSession{radio: r, changed: true}
	d.dir = filepath.Clean(dir)
	d.connectRecorder()
	r.override = func(out []byte) bool {
		r.output.mu.Lock()
		gain := int(math.Round(r.output.volume * 100))
		r.output.mu.Unlock()
		return d.preview.Render(out, gain) || d.saved.Render(out, gain)
	}
	return d
}

func (d *dvrSession) close() {
	d.radio.close()
	d.preview.Close()
	d.saveProgress()
	d.saved.Close()
	if d.exporting != nil {
		<-d.exporting
	}
	if d.store != nil {
		_ = d.store.Close()
	}
}

func (d *dvrSession) nextReply(id uint64, err error, outputs *outputSnapshot, gate *progressGate) (reply, bool) {
	s := d.radio.baseSnapshot(id, err, outputs)
	preview := d.preview.Head()
	s.dvrFields = &dvrFields{Result: d.result, Previewing: preview.Length > 0, PreviewMs: preview.Frame * 1000 / Rate}
	d.result = nil
	if d.changed {
		d.changed = false
		s.Library = &librarySnapshot{LoginEnabled: d.managed, LoginSupported: recording.LoginSupported()}
		if d.store == nil {
			s.Library.Error = d.initError.Error()
		} else {
			state := d.store.Snapshot()
			d.recordingActive = state.ActiveCount != 0
			for i := range state.Schedules {
				state.Schedules[i].StreamURL = ""
			}
			d.refreshGrowing(state)
			recording.AnnotateShowResume(state.Recordings)
			s.Library.Snapshot = state
			d.nextScan = time.Time{}
			if d.managed || state.ActiveCount > 0 {
				interval := 3 * time.Second
				if d.saved.Head().Growing {
					interval = time.Second
				}
				d.nextScan = time.Now().Add(interval)
			}
		}
	}
	if h := d.saved.Head(); h.ID != "" {
		s.SavedID, s.SavedType, s.Speed = h.ID, d.kind, h.Speed
		s.Position, s.Duration = int(h.Frame*1000/Rate), int(h.Length*1000/Rate)
		s.State = "paused"
		s.Playing = false
		if !h.Paused {
			s.State = "buffering"
			if d.manager != nil && d.manager.ready.Load() {
				s.State = "playing"
				s.Playing = true
			}
			if d.manager != nil && d.manager.recovering.Load() {
				s.State = "recovering"
				s.Playing = false
			}
		}
	}
	return d.radio.finishSnapshot(s, gate)
}

// The snapshot is serialized with recorder updates. No filesystem access,
// service RPCs or allocation enter the real-time output callback.
func (d *dvrSession) refreshGrowing(state recording.Snapshot) {
	h := d.saved.Head()
	if !h.Growing || !state.Available {
		return
	}
	for _, row := range state.Recordings {
		if row.ID != h.ID {
			continue
		}
		final := row.Status != "recording"
		length := row.GrowingFrames
		if final {
			length = frames(row.DurationSeconds)
			if !row.Playable {
				break
			}
		} else if length == 0 {
			return
		}
		if d.saved.UpdateGrowing(h.ID, length, final) == nil {
			return
		}
		break
	}
	d.saved.Close()
	d.kind = ""
	d.finish("playGrowing", errors.New("Recording audio is no longer available. Check Library."))
	if d.history == nil && d.manager != nil {
		d.radio.close()
	}
}

func (d *dvrSession) tick() (bool, error) {
	if d.store != nil {
		select {
		case <-d.store.Updates():
			d.changed = true
		default:
		}
		if !d.nextScan.IsZero() && time.Now().After(d.nextScan) {
			d.changed = true
		}
	}
	select {
	case err := <-d.exporting:
		d.exporting = nil
		d.finish("export", err)
	default:
	}
	preview, _, warnings := d.preview.Drain()
	if preview.Length > 0 && (preview.Completed || preview.Paused || len(warnings) > 0) {
		d.endPreview()
		if len(warnings) > 0 {
			d.finish("preview", errors.New("Could not decode the preview."))
		}
	}
	head, completed, warnings := d.saved.Drain()
	// Use the recorder updates we already receive. Never poll a remote
	// owner or copy the library just to decide whether to release memory.
	if !d.reclaimAt.IsZero() && (head.ID != "" || preview.Length > 0 || d.frozen != nil ||
		d.exporting != nil || d.recordingActive || (d.changed && !d.managed)) {
		d.reclaimAt = time.Time{}
	}
	if d.kind == "recording" {
		for _, id := range completed {
			d.progress(id, 0, true)
		}
		if !head.Paused && time.Now().After(d.checkpoint) {
			d.saveProgress()
		}
	}
	if len(warnings) > 0 {
		d.finish("playSaved", errors.New("A recording part could not be read."))
	}
	if head.ID != "" {
		d.radio.finishVerification()
		return true, nil
	}
	active, err := d.radio.tick()
	return active || d.changed || d.result != nil || preview.Length > 0, err
}

// Recorder errors belong to the library. They must never tear down a radio
// stream or kill another capture on this helper.
func (d *dvrSession) finish(action string, err error) {
	if d.result == nil {
		d.result = &libraryResult{Action: action}
	}
	if err != nil {
		d.result.Error = err.Error()
	}
	d.changed = true
}

func (d *dvrSession) apply(c request) error {
	if c.Op == "dvr" {
		if c.DVR == nil {
			return errors.New("missing library command")
		}
		if d.store == nil && c.DVR.Action == "refresh" {
			d.connectRecorder()
		}
		if d.store == nil {
			d.finish(c.DVR.Action, d.initError)
			return nil
		}
		d.result = &libraryResult{Action: c.DVR.Action}
		err := d.command(*c.DVR)
		if c.DVR.Action == "export" && err == nil {
			d.result = nil
		} else {
			d.finish(c.DVR.Action, err)
		}
		return nil
	}
	if c.Op == "tune" {
		// Validate before releasing a saved source or its preview.
		if _, err := d.radio.tuneAddress(c); err != nil {
			return err
		}
	}
	if c.Op == "tune" || c.Op == "stop" || c.Op == "quit" {
		d.endPreview()
		d.saveProgress()
		d.saved.Close()
		d.kind = ""
	} else if h := d.saved.Head(); h.ID != "" {
		switch c.Op {
		case "pause":
			d.saved.Pause(true)
			d.saveProgress()
			return nil
		case "play", "seek":
			if c.Op == "play" && !h.Completed {
				d.saved.Pause(false)
				return nil
			}
			ms := 0
			if c.Op == "seek" && c.Position != nil {
				ms = *c.Position
			}
			if err := d.loadSource(h.ID, d.kind, &ms, h.Speed, c.Op == "seek" && h.Paused, h.Growing); err != nil {
				d.finish("playSaved", err)
			}
			return nil
		case "live":
			return nil
		}
	}
	return d.radio.apply(c)
}

func (d *dvrSession) command(c libraryRequest) error {
	m := d.store
	rev := c.Revision
	switch c.Action {
	case "refresh":
		return nil
	case "enableLogin", "disableLogin", "retryLogin", "updateLogin":
		return d.login(c.Action)
	case "recorderOptions":
		if c.Options == nil {
			return errors.New("Missing recorder options.")
		}
		if err := recording.SetOptions(d.dir, *c.Options); err != nil {
			return err
		}
		m.SetOptions(*c.Options)
		return nil
	case "metadataBackup":
		return m.MetadataBackup()
	case "metadataExport":
		return m.MetadataExport(c.Path)
	case "metadataPreview", "metadataRestore":
		if d.saved.Head().ID != "" || d.frozen != nil || d.exporting != nil {
			return errors.New("Stop saved playback and finish clip editing before restoring.")
		}
		if c.Action == "metadataPreview" {
			return m.MetadataPreview(c.Path, c.ID)
		}
		return m.MetadataRestore(c.Token)
	case "settings":
		c.Settings.Folder = filepath.Clean(c.Settings.Folder)
		return m.SetSettings(rev, c.Settings)
	case "record", "preflight", "schedule", "teamSchedule":
		row := c.Schedule
		addr, err := stationURL(row.StationID, row.StreamURL)
		if err != nil {
			return err
		}
		row.StreamURL = addr
		if c.Action == "teamSchedule" {
			return m.TeamSchedule(rev, row)
		}
		if c.Action == "record" {
			if c.DurationMinutes < 1 || c.DurationMinutes > 720 {
				return errors.New("Choose a duration from 1 to 720 minutes.")
			}
			return m.StartNow(rev, row, time.Duration(c.DurationMinutes)*time.Minute)
		}
		next, err := recording.PreviewSchedule(row, time.Now())
		if err != nil {
			return err
		}
		if row.Enabled && next.NextStart == "" {
			return errors.New("No upcoming recording. Check the date and local clock change.")
		}
		if c.Action == "schedule" {
			return m.UpsertSchedule(rev, row)
		}
		check, err := m.SchedulePreflight(row)
		if err != nil {
			return err
		}
		next.StreamURL = ""
		d.result.Preview = map[string]any{"schedule": next, "preflight": check, "revision": rev}
		return nil
	case "teamCancel":
		return m.TeamCancel(rev, c.ID)
	case "skipAiring", "restoreAiring":
		return m.SetAiringSkipped(rev, c.ID, c.OccurrenceKey, c.Action == "skipAiring")
	case "deleteSchedule":
		return m.DeleteSchedule(rev, c.ID)
	case "extendRecord":
		return m.ExtendRecording(rev, c.ID, c.DurationMinutes)
	case "gameStatus":
		return m.GameStatus(rev, c.ID, recording.GameUpdate{GameID: c.GameID, GameState: c.GameState, ObservedAt: c.ObservedAt})
	case "stopRecord":
		return m.StopRecordingFrom(rev, c.ID, c.StopSource)
	case "playGrowing":
		if c.Speed == 0 {
			c.Speed = 1
		}
		return d.loadSource(c.ID, "recording", c.PositionMs, c.Speed, false, true)
	case "playSaved":
		if c.Speed == 0 {
			c.Speed = 1
		}
		return d.load(c.ID, c.Kind, c.PositionMs, c.Speed, false)
	case "speed":
		h := d.saved.Head()
		if h.ID == "" {
			return errors.New("Select a recording first.")
		}
		ms := int(h.Frame * 1000 / Rate)
		return d.loadSource(h.ID, d.kind, &ms, c.Speed, h.Paused, h.Growing)
	case "bookmark":
		h := d.saved.Head()
		if d.kind != "recording" || h.ID != c.ID {
			return errors.New("Play this recording to bookmark it.")
		}
		if strings.TrimSpace(c.Title) == "" {
			seconds := h.Frame / Rate
			c.Title = fmt.Sprintf("%02d:%02d", seconds/60, seconds%60)
		}
		return m.AddBookmark(h.ID, recording.Bookmark{Name: c.Title, Position: float64(h.Frame) / Rate})
	case "removeBookmark":
		return m.RemoveBookmark(rev, c.ID, c.BookmarkID)
	case "freeze", "preview", "endPreview", "export", "release":
		return d.cut(c)
	case "reveal":
		if c.Kind == "clip" {
			clip, err := m.ClipPath(c.ID)
			d.result.Path = clip.Path
			return err
		}
		_, path, err := m.RecordingPath(c.ID)
		d.result.Path = path
		return err
	}
	if c.ID == "" || (c.Kind != "recording" && c.Kind != "clip") {
		return errors.New("Select an item in Library.")
	}
	if c.Action != "rename" && d.saved.Head().ID == c.ID {
		return errors.New("Stop playback before changing this file.")
	}
	clip := c.Kind == "clip"
	switch c.Action {
	case "rename":
		if strings.TrimSpace(c.Title) == "" {
			return errors.New("Enter a title.")
		}
		if clip {
			return m.RenameClip(rev, c.ID, c.Title)
		}
		return m.RenameRecording(rev, c.ID, c.Title)
	case "remove":
		if clip {
			return m.RemoveClip(rev, c.ID)
		}
		return m.RemoveRecording(rev, c.ID)
	case "delete":
		if clip {
			return m.DeleteClip(rev, c.ID)
		}
		return m.DeleteRecording(rev, c.ID)
	case "locate":
		if c.Path == "" {
			return errors.New("Choose a local file.")
		}
		if clip {
			return m.LocateClip(rev, c.ID, filepath.Clean(c.Path))
		}
		return m.LocateRecording(rev, c.ID, filepath.Clean(c.Path))
	}
	return errors.New("unknown library command")
}
