// Adapted from Yakker d1449db tools/go-player/library.go (licenses/yakker.txt).
package main

import (
	"context"
	"errors"
	"math"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/joega/a-sports-app/audio/internal/recording"
)

func frames(seconds float64) int64 { return int64(math.Round(seconds * Rate)) }

func (d *dvrSession) progress(id string, seconds float64, completed bool) {
	if err := d.store.SetPlaybackProgress(id, seconds, completed); err != nil {
		d.finish("progress", err)
	}
	d.checkpoint = time.Now().Add(10 * time.Second)
}

func (d *dvrSession) checkpointHead(h Playhead) {
	if h.Growing {
		if err := d.store.SetGrowingProgress(h.ID, float64(h.Frame)/Rate); err != nil {
			d.finish("progress", err)
		}
		d.checkpoint = time.Now().Add(10 * time.Second)
		return
	}
	d.progress(h.ID, float64(h.Frame)/Rate, h.Completed)
}

func (d *dvrSession) saveProgress() {
	if h := d.saved.Head(); d.kind == "recording" && h.ID != "" {
		d.checkpointHead(h)
	}
}

func (d *dvrSession) part(row recording.Recording) Part {
	return Part{ID: row.ID, Frames: frames(row.DurationSeconds), Path: func() (string, error) {
		_, path, err := d.store.RecordingPath(row.ID)
		return path, err
	}}
}

// A failed lookup or decode leaves the current source untouched. Resume and
// bookmarks always use source time, independently of the listening speed.
func (d *dvrSession) load(id, kind string, position *int, speed float64, paused bool) error {
	return d.loadSource(id, kind, position, speed, paused, false)
}

func (d *dvrSession) loadSource(id, kind string, position *int, speed float64, paused, chase bool) error {
	var parts []Part
	var start int64
	switch kind {
	case "clip":
		clip, err := d.store.ClipPath(id)
		if err != nil {
			return err
		}
		parts = []Part{{ID: id, Frames: frames(clip.DurationSeconds), Path: func() (string, error) { return clip.Path, nil }}}
	case "recording":
		var row recording.Recording
		var err error
		if chase {
			row, _, err = d.store.GrowingPath(id)
		} else {
			row, _, err = d.store.RecordingPath(id)
		}
		if err != nil {
			return err
		}
		if chase && row.Status == "recording" {
			parts = []Part{{ID: id, Frames: row.GrowingFrames, Path: func() (string, error) {
				_, path, err := d.store.GrowingPath(id)
				return path, err
			}}}
			start = frames(row.ResumePosition)
			break
		}
		chase = false
		parts = []Part{d.part(row)}
		if !row.PlaybackCompleted {
			start = frames(row.ResumePosition)
		}
		for _, next := range recording.PlayablePartsAfter(d.store.Snapshot().Recordings, id) {
			parts = append(parts, d.part(next))
		}
	default:
		return errors.New("Select a recording or clip.")
	}
	if position != nil {
		start = int64(*position) * Rate / 1000
	}
	if parts[0].Frames <= 0 || start < 0 {
		return errors.New("Invalid playback range.")
	}
	previous, oldKind := d.saved.Head(), d.kind
	var err error
	if chase {
		err = d.saved.PlayGrowing(parts[0], min(start, parts[0].Frames), speed, paused)
	} else {
		err = d.saved.Play(parts, min(start, parts[0].Frames-1), speed, paused)
	}
	if err != nil {
		return err
	}
	d.preview.Close()
	if oldKind == "recording" && previous.ID != "" && previous.ID != id {
		d.checkpointHead(previous)
	}
	d.kind = kind
	if d.history != nil {
		d.radio.close()
	}
	d.station, d.failure = "", nil
	if d.manager == nil {
		d.startOutput()
	}
	if paused {
		d.saveProgress()
	}
	d.checkpoint = time.Now().Add(10 * time.Second)
	return nil
}

func (d *dvrSession) endPreview() {
	d.preview.Close()
	if d.history == nil && d.saved.Head().ID == "" && d.manager != nil {
		d.radio.close()
	}
}

func (d *dvrSession) cut(c libraryRequest) error {
	switch c.Action {
	case "freeze":
		return d.freeze(c)
	case "release", "endPreview":
		d.endPreview()
		if c.Action == "release" {
			d.frozen = nil
		}
		return nil
	}
	a := d.frozen
	if a == nil || c.FromMs < 0 || c.FromMs >= c.ToMs || c.ToMs > 120000 || c.ToMs*Rate/1000 > a.Frames() {
		return errors.New("Choose a range within the frozen audio.")
	}
	from, to := c.FromMs*Rate/1000, c.ToMs*Rate/1000
	if c.Action == "preview" {
		if err := d.preview.Preview(a, from, to, c.Loop); err != nil {
			return err
		}
		if d.manager == nil {
			d.startOutput()
		}
		return nil
	}
	if d.exporting != nil {
		return errors.New("A clip is already being saved.")
	}
	clip := d.clip
	clip.Path, clip.Title = filepath.Clean(c.Path), strings.TrimSpace(c.Title)
	if clip.Title == "" || len(clip.Title) > 256 || !filepath.IsAbs(clip.Path) || !strings.EqualFold(filepath.Ext(clip.Path), ".opus") {
		return errors.New("Enter a title and a new .opus filename.")
	}
	if filepath.Dir(clip.Path) == filepath.Clean(d.store.Snapshot().Settings.Folder) {
		if err := os.MkdirAll(filepath.Dir(clip.Path), 0700); err != nil {
			return errors.New("Could not create the recording folder. Check permissions.")
		}
	}
	clip.SourceStart = float64(frames(clip.SourceStart)+from) / Rate
	clip.DurationSeconds = float64(to-from) / Rate
	ch := make(chan error, 1)
	d.exporting = ch
	go func() {
		err := a.Export(context.Background(), clip.Path, from, to)
		if err == nil {
			if err = d.store.AddClip(clip); err != nil {
				err = errors.New("The file was exported, but could not be added to Library. " + err.Error())
			}
		} else {
			err = errors.New("Could not export. Choose a new filename and check free space and permissions.")
		}
		ch <- err
	}()
	return nil
}

// Freeze once before showing the editor. Its handles and preview must refer
// to exactly the same samples even while the rewind ring keeps wrapping.
func (d *dvrSession) freeze(c libraryRequest) error {
	d.endPreview()
	d.frozen = nil
	var a *FrozenAudio
	var err error
	var from, to int64
	var source recording.Clip
	switch c.Kind {
	case "live":
		h := d.history
		if h == nil {
			return errors.New("Tune a station and buffer some audio first.")
		}
		h.mu.Lock()
		first := h.first()
		to = h.cursor
		if h.liveOnly {
			to = first
		}
		h.mu.Unlock()
		from = max(first, to-120*Rate)
		if to-from < Rate/4 {
			return errors.New("Listen a little longer before making a clip.")
		}
		a, err = h.Freeze(from, to)
		source = recording.Clip{StationName: c.StationName, SourceTitle: c.StationName, SourceStart: float64(from-first) / Rate}
	case "recording", "clip":
		var path string
		var length int64
		if c.Kind == "clip" {
			clip, e := d.store.ClipPath(c.ID)
			if e != nil {
				return e
			}
			path, length = clip.Path, frames(clip.DurationSeconds)
			// Carry the original part through every trim, never the parent
			// export's identity, filename or fingerprint.
			source = recording.Clip{StationName: clip.StationName, SourceTitle: clip.SourceTitle,
				SourceRecordingID: clip.SourceRecordingID, SourceStart: clip.SourceStart}
		} else {
			row, filename, e := d.store.RecordingPath(c.ID)
			if e != nil {
				return e
			}
			path, length = filename, frames(row.DurationSeconds)
			source = recording.Clip{StationName: row.StationName, SourceTitle: row.Label, SourceRecordingID: row.ID}
		}
		file, e := OpenSaved(path, length)
		if e != nil {
			return e
		}
		defer file.Close()
		if c.PositionMs != nil {
			from = max(0, int64(*c.PositionMs)*Rate/1000)
		}
		to = min(length, from+120*Rate)
		if from >= to {
			return errors.New("Choose a position before the end of the saved audio.")
		}
		a, err = file.Freeze(context.Background(), from, to)
		source.SourceStart = float64(frames(source.SourceStart)+from) / Rate
	default:
		return errors.New("Select a recording, clip or buffered station.")
	}
	if err != nil {
		return err
	}
	peaks, detail, err := a.ClipPeaks(context.Background())
	if err != nil {
		return err
	}
	d.frozen, d.clip = a, source
	d.result.Cut = map[string]any{"durationMs": a.Frames() * 1000 / Rate, "peaks": peaks, "detail": detail, "windowStartMs": from * 1000 / Rate, "sourceStart": source.SourceStart, "sourceTitle": source.SourceTitle, "kind": c.Kind, "id": c.ID}
	return nil
}
