package recording

// Adapted from Yakker internal/recording/service.go. Only the service owner
// touches the index. Each authenticated connection carries one command.
import (
	"bufio"
	"encoding/json"
	"errors"
	"io"
	"net"
	"time"
)

const (
	serviceProtocol = 1
	requestLimit    = 64 << 10
	replyLimit      = 3 * maxIndexBytes
	serviceTimeout  = 4 * time.Second
)

var (
	ErrServiceUnsupported = errors.New("Login recording is unavailable on this platform.")
	ErrServiceUnavailable = errors.New("Login recorder unavailable. Check the recorder service and retry.")
	ErrServiceProtocol    = errors.New("Login recorder version mismatch. Restart the recorder service.")
)

type serviceRequest struct {
	OccurrenceKey string `json:"occurrenceKey,omitempty"`
	Minutes       int
	Game          GameUpdate
	Version       int
	Action        string
	Revision      int64
	ID, Value     string
	Duration      time.Duration
	Seconds       float64
	Enabled       bool
	Schedule      *Schedule
	Settings      *Settings
	Clip          *Clip
	Bookmark      *Bookmark
	Options       *RecorderOptions
}

type serviceReply struct {
	ServiceDigest string `json:",omitempty"`
	Version       int
	Error         string
	Snapshot      *Snapshot
	Preflight     *SchedulePreflight
	Recording     *Recording
	Path          string
	Clip          *Clip
}

func readServiceMessage(r io.Reader, limit int, value any) error {
	reader := bufio.NewReader(io.LimitReader(r, int64(limit)))
	raw, err := reader.ReadBytes('\n')
	if err != nil {
		return err
	}
	return json.Unmarshal(raw, value)
}

func serveRequest(conn net.Conn, m *Manager, detach func()) bool {
	defer conn.Close()
	var q serviceRequest
	if err := readServiceMessage(conn, requestLimit, &q); err != nil {
		return false
	}
	r := serviceReply{Version: serviceProtocol}
	var err error
	stop := false
	switch {
	case q.Version != serviceProtocol:
		err = ErrServiceProtocol
	case q.Action == "stopIdle":
		err = m.closeIdle(detach)
		stop = !errors.Is(err, ErrRecorderBusy)
	default:
		err = dispatch(m, q, &r)
	}
	if err != nil {
		r.Error = err.Error()
	}
	_ = json.NewEncoder(conn).Encode(r)
	return stop
}

func dispatch(m *Manager, q serviceRequest, r *serviceReply) error {
	switch q.Action {
	case "snapshot":
		state := m.Snapshot()
		r.Snapshot = &state
		r.ServiceDigest = serviceDigest()
		return nil
	case "preflight":
		if q.Schedule != nil {
			var err error
			r.Preflight, err = m.SchedulePreflight(*q.Schedule)
			return err
		}
	case "growingPath":
		row, path, err := m.GrowingPath(q.ID)
		r.Recording, r.Path = &row, path
		return err
	case "growingProgress":
		return m.SetGrowingProgress(q.ID, q.Seconds)
	case "recordingPath":
		row, path, err := m.RecordingPath(q.ID)
		r.Recording, r.Path = &row, path
		return err
	case "clipPath":
		clip, err := m.ClipPath(q.ID)
		r.Clip = &clip
		return err
	case "options":
		if q.Options == nil {
			break
		}
		m.SetOptions(*q.Options)
		return nil
	case "sleepProtection":
		m.SetSleepProtection(q.Enabled)
		return nil
	case "setSettings":
		if q.Settings == nil {
			break
		}
		return m.SetSettings(q.Revision, *q.Settings)
	case "teamSchedule", "teamScheduleGame":
		if q.Schedule != nil {
			return m.TeamSchedule(q.Revision, *q.Schedule)
		}
	case "teamCancel":
		return m.TeamCancel(q.Revision, q.ID)
	case "upsertSchedule", "upsertScheduleGame":
		if q.Schedule == nil {
			break
		}
		return m.UpsertSchedule(q.Revision, *q.Schedule)
	case "startNow":
		if q.Schedule == nil {
			break
		}
		return m.StartNow(q.Revision, *q.Schedule, q.Duration)
	case "skipAiring", "restoreAiring":
		return m.SetAiringSkipped(q.Revision, q.ID, q.OccurrenceKey, q.Action == "skipAiring")
	case "deleteSchedule":
		return m.DeleteSchedule(q.Revision, q.ID)
	case "extendRecording":
		return m.ExtendRecording(q.Revision, q.ID, q.Minutes)
	case "gameStatus":
		return m.GameStatus(q.Revision, q.ID, q.Game)
	case "stopRecording":
		return m.StopRecordingFrom(q.Revision, q.ID, q.Value)
	case "setPlaybackProgress":
		return m.SetPlaybackProgress(q.ID, q.Seconds, q.Enabled)
	case "addClip":
		if q.Clip == nil {
			break
		}
		return m.AddClip(*q.Clip)
	case "locateClip":
		return m.LocateClip(q.Revision, q.ID, q.Value)
	case "removeClip":
		return m.RemoveClip(q.Revision, q.ID)
	case "deleteClip":
		return m.DeleteClip(q.Revision, q.ID)
	case "addBookmark":
		if q.Bookmark == nil {
			break
		}
		return m.AddBookmark(q.ID, *q.Bookmark)
	case "removeBookmark":
		return m.RemoveBookmark(q.Revision, q.ID, q.Value)
	case "renameClip":
		return m.RenameClip(q.Revision, q.ID, q.Value)
	case "renameRecording":
		return m.RenameRecording(q.Revision, q.ID, q.Value)
	case "locateRecording":
		return m.LocateRecording(q.Revision, q.ID, q.Value)
	case "removeRecording":
		return m.RemoveRecording(q.Revision, q.ID)
	case "deleteRecording":
		return m.DeleteRecording(q.Revision, q.ID)
	case "metadataBackup":
		return m.MetadataBackup()
	case "metadataExport":
		return m.MetadataExport(q.Value)
	case "metadataPreview":
		return m.MetadataPreview(q.Value, q.ID)
	case "metadataRestore":
		return m.MetadataRestore(q.ID)
	}
	return errors.New("Invalid recorder command.")
}
