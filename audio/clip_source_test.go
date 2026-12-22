package main

import (
	"math"
	"os"
	"path/filepath"
	"testing"

	"github.com/joega/a-sports-app/audio/internal/recording"
)

// The deck has just crossed an interruption. A clip belongs to this part's
// own timeline, regardless of the earlier audio, gap or current playback rate.
func checkRecoveredClip(t *testing.T, d *dvrSession, part recording.Recording) {
	if err := d.apply(request{Op: "pause"}); err != nil {
		t.Fatal(err)
	}
	dvrCommand(t, d, libraryRequest{Action: "speed", Speed: 1.5}, false)
	offset := 153
	s := dvrCommand(t, d, libraryRequest{Action: "freeze", Kind: "recording", ID: part.ID, PositionMs: &offset}, false)
	cut := s.Result.Cut.(map[string]any)
	if cut["id"] != part.ID || cut["sourceStart"] != .153 || len(cut["detail"].([]uint16)) == 0 {
		t.Fatal("incorrect source window", cut["id"], cut["sourceStart"])
	}
	s = dvrCommand(t, d, libraryRequest{Action: "export", FromMs: 150, ToMs: 450,
		Title: "After recovery", Path: filepath.Join(t.TempDir(), "recovered.opus")}, false)
	clip := s.Library.Clips[0]
	if clip.SourceRecordingID != part.ID || frames(clip.SourceStart) != 303*Rate/1000 || clip.DurationSeconds != .3 {
		t.Fatal("incorrect part or source time", clip)
	}
	dvrCommand(t, d, libraryRequest{Action: "release"}, false)
	if err := d.apply(request{Op: "stop"}); err != nil {
		t.Fatal(err)
	}

	offset = 17
	s = dvrCommand(t, d, libraryRequest{Action: "freeze", Kind: "clip", ID: clip.ID, PositionMs: &offset}, false)
	cut = s.Result.Cut.(map[string]any)
	if cut["windowStartMs"] != int64(17) || cut["sourceStart"] != .32 {
		t.Fatal("incorrect clip window", cut["windowStartMs"], cut["sourceStart"])
	}
	s = dvrCommand(t, d, libraryRequest{Action: "export", FromMs: 33, ToMs: 240,
		Title: "Trimmed", Path: filepath.Join(t.TempDir(), "shorter.opus")}, false)
	trimmed := s.Library.Clips[0]
	if len(s.Library.Clips) != 2 || trimmed.ID == clip.ID || trimmed.SourceRecordingID != part.ID ||
		trimmed.SourceTitle != clip.SourceTitle || trimmed.SourceStart != .353 || trimmed.DurationSeconds != .207 {
		t.Fatal("incorrect trim", s.Library.Clips)
	}
	dvrCommand(t, d, libraryRequest{Action: "release"}, false)
	dvrCommand(t, d, libraryRequest{Action: "delete", Kind: "clip", ID: clip.ID}, false)

	moved := filepath.Join(t.TempDir(), part.Filename)
	if err := os.Rename(filepath.Join(part.Folder, part.Filename), moved); err != nil {
		t.Fatal(err)
	}
	s = dvrCommand(t, d, libraryRequest{Action: "locate", Kind: "recording", ID: part.ID, Path: moved}, false)
	original := s.Library.Clips[0]
	if original.SourceRecordingID != part.ID || original.SourceStart != trimmed.SourceStart {
		t.Fatal("relocation changed the clip source", original)
	}
	// Open paused so the output callback cannot advance even one frame.
	ms := int(math.Round(original.SourceStart * 1000))
	if err := d.load(original.SourceRecordingID, "recording", &ms, 1, true); err != nil {
		t.Fatal(err)
	}
	if head := d.saved.Head(); head.ID != part.ID || head.Frame != 353*Rate/1000 {
		t.Fatal("original opened at the wrong sample", head)
	}
}
