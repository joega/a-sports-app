package recording

import (
	"encoding/json"
	"errors"
	"time"
)

// Store is the library surface used by the audio session in both modes.
type Store interface {
	Updates() <-chan struct{}
	Snapshot() Snapshot
	Close() error
	SchedulePreflight(Schedule) (*SchedulePreflight, error)
	RecordingPath(string) (Recording, string, error)
	GrowingPath(string) (Recording, string, error)
	SetGrowingProgress(string, float64) error
	ClipPath(string) (Clip, error)
	SetSleepProtection(bool)
	SetOptions(RecorderOptions)
	SetSettings(int64, Settings) error
	UpsertSchedule(int64, Schedule) error
	TeamSchedule(int64, Schedule) error
	TeamCancel(int64, string) error
	StartNow(int64, Schedule, time.Duration) error
	DeleteSchedule(int64, string) error
	SetAiringSkipped(int64, string, string, bool) error
	StopRecordingFrom(int64, string, string) error
	ExtendRecording(int64, string, int) error
	GameStatus(int64, string, GameUpdate) error
	SetPlaybackProgress(string, float64, bool) error
	AddClip(Clip) error
	LocateClip(int64, string, string) error
	RemoveClip(int64, string) error
	DeleteClip(int64, string) error
	AddBookmark(string, Bookmark) error
	RemoveBookmark(int64, string, string) error
	RenameClip(int64, string, string) error
	RenameRecording(int64, string, string) error
	LocateRecording(int64, string, string) error
	RemoveRecording(int64, string) error
	DeleteRecording(int64, string) error
	MetadataBackup() error
	MetadataExport(string) error
	MetadataPreview(string, string) error
	MetadataRestore(string) error
}

func (c remoteStore) SetSettings(revision int64, settings Settings) error {
	return c.command(serviceRequest{Action: "setSettings", Revision: revision, Settings: &settings})
}
func (c remoteStore) UpsertSchedule(revision int64, schedule Schedule) error {
	action := "upsertSchedule"
	if schedule.AutoExtend || schedule.GameID != "" {
		action += "Game"
	}
	return c.command(serviceRequest{Action: action, Revision: revision, Schedule: &schedule})
}

// Distinct actions ensure an older login recorder rejects the operation
// instead of dropping ownership fields or deleting an unrelated schedule.
func (c remoteStore) TeamSchedule(revision int64, schedule Schedule) error {
	action := "teamSchedule"
	if schedule.AutoExtend || schedule.GameID != "" {
		action += "Game"
	}
	return c.command(serviceRequest{Action: action, Revision: revision, Schedule: &schedule})
}
func (c remoteStore) TeamCancel(revision int64, id string) error {
	return c.command(serviceRequest{Action: "teamCancel", Revision: revision, ID: id})
}
func (c remoteStore) StartNow(revision int64, schedule Schedule, duration time.Duration) error {
	return c.command(serviceRequest{Action: "startNow", Revision: revision, Schedule: &schedule, Duration: duration})
}
func (c remoteStore) DeleteSchedule(revision int64, id string) error {
	return c.command(serviceRequest{Action: "deleteSchedule", Revision: revision, ID: id})
}
func (c remoteStore) SetAiringSkipped(revision int64, id, key string, skipped bool) error {
	action := "restoreAiring"
	if skipped {
		action = "skipAiring"
	}
	return c.command(serviceRequest{Action: action, Revision: revision, ID: id, OccurrenceKey: key})
}
func (c remoteStore) ExtendRecording(revision int64, id string, minutes int) error {
	return c.command(serviceRequest{Action: "extendRecording", Revision: revision, ID: id, Minutes: minutes})
}
func (c remoteStore) GameStatus(revision int64, id string, update GameUpdate) error {
	return c.command(serviceRequest{Action: "gameStatus", Revision: revision, ID: id, Game: update})
}
func (c remoteStore) StopRecordingFrom(revision int64, id, source string) error {
	// Older login recorders accept Stop but ignore its optional origin.
	return c.command(serviceRequest{Action: "stopRecording", Revision: revision, ID: id, Value: source})
}
func (c remoteStore) SetPlaybackProgress(id string, seconds float64, enabled bool) error {
	return c.command(serviceRequest{Action: "setPlaybackProgress", ID: id, Seconds: seconds, Enabled: enabled})
}
func (c remoteStore) AddClip(clip Clip) error {
	return c.command(serviceRequest{Action: "addClip", Clip: &clip})
}
func (c remoteStore) LocateClip(revision int64, id string, value string) error {
	return c.command(serviceRequest{Action: "locateClip", Revision: revision, ID: id, Value: value})
}
func (c remoteStore) RemoveClip(revision int64, id string) error {
	return c.command(serviceRequest{Action: "removeClip", Revision: revision, ID: id})
}
func (c remoteStore) DeleteClip(revision int64, id string) error {
	return c.command(serviceRequest{Action: "deleteClip", Revision: revision, ID: id})
}
func (c remoteStore) AddBookmark(id string, bookmark Bookmark) error {
	return c.command(serviceRequest{Action: "addBookmark", ID: id, Bookmark: &bookmark})
}
func (c remoteStore) RemoveBookmark(revision int64, id string, value string) error {
	return c.command(serviceRequest{Action: "removeBookmark", Revision: revision, ID: id, Value: value})
}
func (c remoteStore) RenameClip(revision int64, id string, value string) error {
	return c.command(serviceRequest{Action: "renameClip", Revision: revision, ID: id, Value: value})
}
func (c remoteStore) RenameRecording(revision int64, id string, value string) error {
	return c.command(serviceRequest{Action: "renameRecording", Revision: revision, ID: id, Value: value})
}
func (c remoteStore) LocateRecording(revision int64, id string, value string) error {
	return c.command(serviceRequest{Action: "locateRecording", Revision: revision, ID: id, Value: value})
}
func (c remoteStore) RemoveRecording(revision int64, id string) error {
	return c.command(serviceRequest{Action: "removeRecording", Revision: revision, ID: id})
}
func (c remoteStore) DeleteRecording(revision int64, id string) error {
	return c.command(serviceRequest{Action: "deleteRecording", Revision: revision, ID: id})
}
func (c remoteStore) MetadataBackup() error {
	return c.command(serviceRequest{Action: "metadataBackup"})
}
func (c remoteStore) MetadataExport(value string) error {
	return c.command(serviceRequest{Action: "metadataExport", Value: value})
}
func (c remoteStore) MetadataPreview(value string, id string) error {
	return c.command(serviceRequest{Action: "metadataPreview", Value: value, ID: id})
}
func (c remoteStore) MetadataRestore(id string) error {
	return c.command(serviceRequest{Action: "metadataRestore", ID: id})
}

type remoteStore struct{ dir string }

// Remote reconnects on every call. The audio session polls snapshots so it
// can also discover an owner started or restarted after the app opened.
func Remote(dir string) Store                  { return remoteStore{dir} }
func (c remoteStore) Close() error             { return nil }
func (c remoteStore) Updates() <-chan struct{} { return nil }
func StopIdle(dir string) error                { return remoteStore{dir}.command(serviceRequest{Action: "stopIdle"}) }

func (c remoteStore) command(q serviceRequest) error {
	_, err := c.call(q)
	return err
}

func (c remoteStore) call(q serviceRequest) (serviceReply, error) {
	var r serviceReply
	q.Version = serviceProtocol
	data, err := json.Marshal(q)
	if err != nil || len(data)+1 > requestLimit {
		return r, errors.New("Invalid or oversized recorder request.")
	}
	conn, err := c.connect()
	if err != nil {
		return r, err
	}
	defer conn.Close()
	if q.Action == "snapshot" || q.Action == "growingPath" || q.Action == "growingProgress" {
		_ = conn.SetDeadline(time.Now().Add(500 * time.Millisecond))
	}
	if _, err = conn.Write(append(data, '\n')); err != nil {
		return r, ErrServiceUnavailable
	}
	if err = readServiceMessage(conn, replyLimit, &r); err != nil {
		return r, ErrServiceUnavailable
	}
	if r.Version != serviceProtocol {
		return r, ErrServiceProtocol
	}
	if r.Error == "Invalid recorder command." {
		return r, ErrServiceProtocol
	}
	if r.Error == ErrRecorderBusy.Error() {
		return r, ErrRecorderBusy
	}
	if r.Error != "" {
		return r, errors.New(r.Error)
	}
	return r, nil
}
func (c remoteStore) Snapshot() Snapshot {
	r, err := c.call(serviceRequest{Action: "snapshot"})
	if err != nil {
		return Snapshot{Error: err.Error()}
	}
	if r.Snapshot == nil {
		return Snapshot{Error: ErrServiceProtocol.Error()}
	}
	// A pre-update recorder has no digest. It still supports stopIdle.
	r.Snapshot.LoginUpdateAvailable = serviceDigest() != "" && r.ServiceDigest != serviceDigest()
	return *r.Snapshot
}
func (c remoteStore) SetOptions(opts RecorderOptions) {
	_ = c.command(serviceRequest{Action: "options", Options: &opts})
}
func (c remoteStore) SetSleepProtection(enabled bool) {
	_ = c.command(serviceRequest{Action: "sleepProtection", Enabled: enabled})
}
func (c remoteStore) SchedulePreflight(schedule Schedule) (*SchedulePreflight, error) {
	r, err := c.call(serviceRequest{Action: "preflight", Schedule: &schedule})
	if err == nil && r.Preflight == nil {
		err = ErrServiceProtocol
	}
	return r.Preflight, err
}
func (c remoteStore) RecordingPath(id string) (Recording, string, error) {
	return c.recordingPath("recordingPath", id)
}
func (c remoteStore) GrowingPath(id string) (Recording, string, error) {
	return c.recordingPath("growingPath", id)
}
func (c remoteStore) SetGrowingProgress(id string, seconds float64) error {
	return c.command(serviceRequest{Action: "growingProgress", ID: id, Seconds: seconds})
}
func (c remoteStore) recordingPath(action, id string) (Recording, string, error) {
	r, err := c.call(serviceRequest{Action: action, ID: id})
	if err != nil {
		return Recording{}, "", err
	}
	if r.Recording == nil {
		return Recording{}, "", ErrServiceProtocol
	}
	return *r.Recording, r.Path, nil
}
func (c remoteStore) ClipPath(id string) (Clip, error) {
	r, err := c.call(serviceRequest{Action: "clipPath", ID: id})
	if err != nil {
		return Clip{}, err
	}
	if r.Clip == nil {
		return Clip{}, ErrServiceProtocol
	}
	return *r.Clip, nil
}
