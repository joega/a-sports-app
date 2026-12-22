package recording

import (
	"errors"
	"time"
)

const extensionCap = 2 * time.Hour

// Extension belongs to an occurrence, including its linked recovery parts.
// OriginalCaptureEnd freezes the padded deadline before the first change.
type Extension struct {
	GameID             string `json:"gameId,omitempty"`
	AutoExtend         bool   `json:"autoExtend,omitempty"`
	OriginalCaptureEnd string `json:"originalCaptureEnd,omitempty"`
	ManualEnd          string `json:"manualEnd,omitempty"`
	LastObservation    string `json:"lastObservation,omitempty"`
	GameFinal          bool   `json:"gameFinal,omitempty"`
	ExtensionMinutes   int    `json:"extensionMinutes,omitempty"`
	ExtensionStatus    string `json:"extensionStatus,omitempty"`
}

type GameUpdate struct {
	GameID, GameState, ObservedAt string
}

func (s Schedule) gameID() string {
	if s.GameID != "" {
		return s.GameID
	}
	return s.TeamGame
}

func (r Recording) originalEnd() time.Time {
	if r.OriginalCaptureEnd != "" {
		return parseTime(r.OriginalCaptureEnd)
	}
	return r.captureEnd()
}

func (r Recording) extensionMinutes() int {
	return max(0, int((r.captureEnd().Sub(r.originalEnd())+time.Minute-1)/time.Minute))
}

func (r Recording) validExtension() bool {
	if (r.AutoExtend || r.GameID != "") && !teamKey.MatchString(r.GameID) ||
		(r.GameFinal || r.LastObservation != "") && (!r.AutoExtend || parseTime(r.LastObservation).IsZero()) ||
		!textOK(r.ExtensionStatus, 256) || r.ExtensionMinutes != r.extensionMinutes() {
		return false
	}
	if r.OriginalCaptureEnd == "" {
		return r.ManualEnd == "" && !r.GameFinal && r.LastObservation == ""
	}
	end, original := r.captureEnd(), r.originalEnd()
	return r.CaptureEnd != "" && !original.IsZero() && !end.After(original.Add(extensionCap)) &&
		(!end.Before(original) || r.GameFinal && !end.Before(r.captureStart())) &&
		(r.ManualEnd == "" || !parseTime(r.ManualEnd).IsZero() && !parseTime(r.ManualEnd).After(end))
}

func (m *Manager) ExtendRecording(revision int64, id string, minutes int) error {
	if minutes != 15 && minutes != 30 {
		return errors.New("Choose a 15 or 30 minute extension.")
	}
	return m.changeEnd(revision, id, minutes, nil)
}

func (m *Manager) GameStatus(revision int64, id string, update GameUpdate) error {
	return m.changeEnd(revision, id, 0, &update)
}

func (m *Manager) changeEnd(revision int64, id string, minutes int, update *GameUpdate) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if err := m.writable(revision); err != nil {
		return err
	}
	job := m.jobs[id]
	inactive := errors.New("Recording is no longer active.")
	if job == nil || job.stopping || job.completed {
		return inactive
	}
	now := m.config.Now()
	s := m.state.clone()
	var row *Recording
	for i := range s.Recordings {
		if s.Recordings[i].ID == id {
			row = &s.Recordings[i].Recording
			break
		}
	}
	if row == nil || row.Status != "recording" || !now.Before(row.captureEnd()) {
		return inactive
	}
	old, base := row.captureEnd(), row.originalEnd()
	limit := base.Add(extensionCap)
	end := old.Add(time.Duration(minutes) * time.Minute)
	if update == nil {
		if end.After(limit) {
			return errors.New("Extensions are limited to two hours beyond the original recording window.")
		}
		row.ManualEnd = timestamp(end)
		row.ExtensionStatus = "Extended manually"
	} else {
		if !row.AutoExtend || update.GameID != row.GameID || row.GameFinal {
			return errors.New("Game tracking is not active for this recording.")
		}
		seen := parseTime(update.ObservedAt)
		if seen.Before(parseTime(row.StartedAt)) || seen.After(now) || now.Sub(seen) > 2*time.Minute || !seen.After(parseTime(row.LastObservation)) {
			return errors.New("Game update is stale or out of order.")
		}
		switch update.GameState {
		case "live", "delayed":
			if old.Sub(now) > 5*time.Minute {
				return nil
			}
			end = old.Add(15 * time.Minute)
			row.ExtensionStatus = "Extended for a live game"
			if update.GameState == "delayed" {
				row.ExtensionStatus = "Extended for a game delay"
			}
		case "final":
			// A final is terminal. Repeated polls cannot slide the deadline.
			padding := base.Sub(parseTime(row.PlannedEnd))
			end = seen.Add(padding)
			if end.Before(now) {
				end = now
			}
			if floor := parseTime(row.ManualEnd); end.Before(floor) {
				end = floor
			}
			row.GameFinal = true
			row.ExtensionStatus = "Final confirmed"
		default:
			return errors.New("Unknown game status.")
		}
		if !end.Before(limit) {
			end = limit
			row.ExtensionStatus = "Two-hour extension limit reached"
			if old.Equal(limit) && !row.GameFinal {
				return nil
			}
		}
		row.LastObservation = timestamp(seen)
	}
	if end.After(old) {
		if err := m.checkExtensionLocked(*row, now, end); err != nil {
			return err
		}
	}
	row.OriginalCaptureEnd = timestamp(base)
	row.CaptureEnd = timestamp(end)
	row.ExtensionMinutes = row.extensionMinutes()
	// If persistence fails the manager stops captures and enters its normal
	// metadata failure path. Never report success for an already expired timer.
	if !end.Equal(old) && !job.capture.SetEnd(end) {
		return inactive
	}
	return m.commit(s)
}

func (m *Manager) checkExtensionLocked(row Recording, now, end time.Time) error {
	settings := m.state.Settings
	windows := m.captureWindowsLocked(now, end, "", row.ID)
	if firstCaptureConflict(row.captureEnd(), end, windows, settings.Concurrency, time.UTC) != nil {
		return errors.New("Extension would conflict with another recording.")
	}
	// Reserve the remaining audio, including jobs sharing the library.
	required := end.Sub(now)
	for _, w := range windows {
		start := w.start
		if start.Before(now) {
			start = now
		}
		if w.end.After(start) {
			required += w.end.Sub(start)
		}
	}
	bytes := int64(required/time.Second+1) * (captureBitsPerSecond / 8)
	free, err := m.freeBytes(row.Folder)
	if err != nil {
		return errors.New("Cannot verify available recording space.")
	}
	if bytes > settings.StorageCapBytes-m.usedLocked() || bytes > free-settings.FreeSpaceReserveBytes {
		return errors.New("Not enough recording space to extend.")
	}
	return nil
}
