package main

import (
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"

	"github.com/joega/a-sports-app/audio/internal/recording"
)

// Migration never starts the manager: even a short-lived manager could run a
// legacy schedule, reconcile files or write a cursor to the source index.
type migrationRequest struct {
	Action                         string
	Dirs                           []string
	Stage, Final, Backup, Expected string
}

func sampleImportedAudio(path string, seconds float64) error {
	length := frames(seconds)
	if length <= 0 {
		return errors.New("empty recording")
	}
	f, err := OpenSaved(path, length)
	if err != nil {
		return err
	}
	defer f.Close()
	var samples [1920]int16
	for _, start := range []int64{0, length / 2, max(0, length-960)} {
		if err := f.SeekFrames(start); err != nil {
			return err
		}
		want := min(960, length-start)
		got, err := f.ReadPCM(samples[:want*2])
		if err != nil || int64(got) != want {
			return errors.New("could not decode saved audio")
		}
	}
	return nil
}

func runMigration(r migrationRequest) (map[string]any, error) {
	if len(r.Dirs) > 3 {
		return nil, errors.New("too many recording libraries")
	}
	var individual []recording.MigrationReport
	for _, dir := range r.Dirs {
		if !filepath.IsAbs(dir) {
			return nil, errors.New("invalid recording directory")
		}
		single, err := recording.InspectMigration([]string{dir})
		if err != nil {
			return nil, fmt.Errorf("cannot inspect library %d: %w", len(individual)+1, err)
		}
		individual = append(individual, single.Report)
	}
	p, err := recording.InspectMigration(r.Dirs)
	if err != nil {
		return nil, err
	}
	if r.Expected != "" && r.Expected != p.Report.Digest {
		return nil, errors.New("recordings changed since review")
	}
	switch r.Action {
	case "preview":
	case "verify":
		if r.Backup != "" {
			if err = recording.VerifyMigrationBackup(r.Backup); err != nil {
				return nil, err
			}
		}
		if err = p.CheckAudio(sampleImportedAudio); err != nil {
			return nil, err
		}
	case "stage":
		if r.Expected == "" || !filepath.IsAbs(r.Stage) || !filepath.IsAbs(r.Final) || !filepath.IsAbs(r.Backup) {
			return nil, errors.New("invalid stage request")
		}
		if err = p.CheckAudio(sampleImportedAudio); err != nil {
			return nil, err
		}
		if err = p.Backup(r.Backup); err != nil {
			return nil, err
		}
		if err = p.Stage(r.Stage, r.Final); err != nil {
			return nil, err
		}
		if err = p.VerifyStaged(r.Stage); err != nil {
			return nil, err
		}
	default:
		return nil, errors.New("unknown migration action")
	}
	if err = p.Verify(); err != nil {
		return nil, err
	}
	return map[string]any{"combined": p.Report, "sources": individual}, nil
}

func migrationCommand() {
	var r migrationRequest
	if json.NewDecoder(io.LimitReader(os.Stdin, maxMessage)).Decode(&r) != nil {
		fmt.Fprintln(os.Stderr, "Invalid migration request.")
		os.Exit(1)
	}
	reply, err := runMigration(r)
	if err != nil {
		// Never echo untrusted metadata or a stream URL to the calling UI.
		fmt.Fprintln(os.Stderr, "Library migration failed:", err)
		os.Exit(1)
	}
	if json.NewEncoder(os.Stdout).Encode(reply) != nil {
		os.Exit(1)
	}
}
