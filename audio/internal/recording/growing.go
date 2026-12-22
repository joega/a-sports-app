package recording

import (
	"errors"
	"math"
	"os"
	"time"
)

// A backend without page-level progress continues to record normally.
type growingCapture interface {
	GrowingFrames(os.FileInfo) int64
}

func (m *Manager) growingSnapshotLocked(r *Recording, info os.FileInfo) {
	job := m.jobs[r.ID]
	if job == nil || m.closed || m.readOnly {
		return
	}
	if growing, ok := job.capture.(growingCapture); ok {
		r.GrowingFrames = growing.GrowingFrames(info)
		r.ResumePosition = min(job.listeningPosition, float64(r.GrowingFrames)/48000)
		r.LastPlayedAt = job.listeningAt
	}
}

// GrowingPath also resolves the final filename when a stop races a refresh.
// Ordinary playback, export and editing keep their finalized-only lookup.
func (m *Manager) GrowingPath(id string) (Recording, string, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, r := range m.state.Recordings {
		if r.ID != id || r.Deleting {
			continue
		}
		info, path, err := managedInfo(r)
		if err != nil || info.Size() == 0 {
			return Recording{}, "", errors.New("Recording audio is missing or not ready.")
		}
		row := r.Recording
		row.Bytes = info.Size()
		if r.Status == "recording" {
			row.Playable = false
			m.growingSnapshotLocked(&row, info)
			if row.GrowingFrames <= 0 {
				return Recording{}, "", errors.New("Waiting for the first complete audio page.")
			}
		} else if row.DurationSeconds <= 0 {
			return Recording{}, "", errors.New("No playable audio available.")
		}
		return row, path, nil
	}
	return Recording{}, "", errors.New("Recording not found.")
}

// Keep ordering deterministic even for rapid switches or a clock correction.
func (m *Manager) nextPlayedAtLocked() string {
	at := m.config.Now().UTC().Truncate(time.Millisecond)
	for _, other := range m.state.Recordings {
		if previous := parseTime(other.LastPlayedAt); !at.After(previous) {
			at = previous.Add(time.Millisecond)
		}
	}
	for _, job := range m.jobs {
		if previous := parseTime(job.listeningAt); !at.After(previous) {
			at = previous.Add(time.Millisecond)
		}
	}
	return timestamp(at)
}

// Listening should never trigger a recorder index write or stop a capture.
// The normal finalization commit includes the latest session position.
func (m *Manager) SetGrowingProgress(id string, seconds float64) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if math.IsNaN(seconds) || math.IsInf(seconds, 0) || seconds < 0 {
		return errors.New("Invalid playback position.")
	}
	if m.closed || m.readOnly {
		return errors.New("Recorder unavailable.")
	}
	for i := range m.state.Recordings {
		r := &m.state.Recordings[i]
		if r.ID != id || r.Deleting {
			continue
		}
		if r.Status != "recording" {
			// An in-flight checkpoint can cross the rename. Keep it for this
			// session and the next ordinary save, never reopen the writer.
			if r.DurationSeconds > 0 && !r.PlaybackCompleted {
				r.ResumePosition = min(seconds, r.DurationSeconds)
				r.LastPlayedAt = m.nextPlayedAtLocked()
			}
			return nil
		}
		info, _, err := managedInfo(*r)
		if err != nil {
			return err
		}
		row := r.Recording
		m.growingSnapshotLocked(&row, info)
		if row.GrowingFrames <= 0 {
			return errors.New("No complete audio pages available.")
		}
		job := m.jobs[id]
		job.listeningPosition = min(seconds, float64(row.GrowingFrames)/48000)
		job.listeningAt = m.nextPlayedAtLocked()
		return nil
	}
	return errors.New("Recording not found.")
}
