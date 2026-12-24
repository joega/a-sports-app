package recording

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func privateRuntime(t *testing.T) {
	t.Helper()
	base, err := os.MkdirTemp("", "dvr-")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { os.RemoveAll(base) })
	t.Setenv("XDG_RUNTIME_DIR", base)
}

func serveFixture(t *testing.T, m *Manager) <-chan error {
	t.Helper()
	dir := m.config.DataDir
	done := make(chan error, 1)
	ctx, cancel := context.WithCancel(t.Context())
	go func() { defer close(done); done <- Serve(ctx, m, dir) }()
	t.Cleanup(func() {
		cancel()
		select {
		case err := <-done:
			if err != nil {
				t.Error(err)
			}
		case <-time.After(5 * time.Second):
			t.Error("service did not stop")
		}
	})
	for until := time.Now().Add(2 * time.Second); time.Now().Before(until); {
		if Remote(dir).Snapshot().Available {
			return done
		}
		select {
		case err := <-done:
			t.Fatalf("service exited: %v", err)
		case <-time.After(time.Millisecond):
		}
	}
	t.Fatal("service never became available")
	return nil
}

func TestLoginSkipAiring(t *testing.T) {
	privateRuntime(t)
	t.Setenv("TZ", "UTC")
	m, _, _ := engineFixture(t)
	saveRule(t, m, rule("weekly"))
	serveFixture(t, m)
	c := Remote(m.config.DataDir)
	for _, skipped := range []bool{true, false} {
		s := c.Snapshot()
		if err := c.SetAiringSkipped(s.Revision, "weekly", "weekly:2026-01-05", skipped); err != nil {
			t.Fatal(err)
		}
		f := c.Snapshot().Forecast
		if f == nil || len(f.Occurrences) != 1 || f.Occurrences[0].Skipped != skipped {
			t.Fatalf("login recorder did not apply change: %+v", f)
		}
	}
}

func TestServiceIdleHandoffAndReconnect(t *testing.T) {
	privateRuntime(t)
	m, now, count := engineFixture(t)
	dir := m.config.DataDir
	c := Remote(dir)
	if s := c.Snapshot(); s.Available || s.Error == "" {
		t.Fatal(s)
	}
	done := serveFixture(t, m)
	opts := RecorderOptions{NotifyOutcomes: true}
	c.SetOptions(opts)
	before := c.Snapshot()
	if before.Options != opts {
		t.Fatal(before.Options)
	}
	c.SetOptions(RecorderOptions{})
	s := rule("remote")
	if p, err := c.SchedulePreflight(s); err != nil || p == nil {
		t.Fatal(p, err)
	}
	if err := c.UpsertSchedule(before.Revision, s); err != nil {
		t.Fatal(err)
	}
	if err := c.DeleteSchedule(before.Revision, s.ID); err == nil {
		t.Fatal("stale mutation succeeded")
	}
	if err := c.MetadataBackup(); err != nil {
		t.Fatal(err)
	}
	if len(c.Snapshot().Metadata.Backups) == 0 {
		t.Fatal("missing metadata backup")
	}
	if err := c.Close(); err != nil {
		t.Fatal(err)
	}
	if _, err := Open(m.config); !errors.Is(err, ErrRecorderOwned) {
		t.Fatal("detaching lost ownership", err)
	}
	*now = now.Add(time.Hour)
	tick(m)
	c = Remote(dir)
	if s := c.Snapshot(); s.ActiveCount != 1 || *count != 1 {
		t.Fatal(s)
	}
	if err := StopIdle(dir); !errors.Is(err, ErrRecorderBusy) {
		t.Fatal(err)
	}
	if err := m.CloseIdle(); !errors.Is(err, ErrRecorderBusy) {
		t.Fatal(err)
	}
	if _, err := Open(m.config); !errors.Is(err, ErrRecorderOwned) {
		t.Fatal("busy handoff lost ownership", err)
	}
	active := c.Snapshot()
	if active.ActiveCount != 1 || *count != 1 {
		t.Fatal(active)
	}
	if err := c.StopRecordingFrom(active.Revision, active.Recordings[0].ID, "compact"); err != nil {
		t.Fatal(err)
	}
	waitFinished(t, m)
	if err := StopIdle(dir); err != nil {
		t.Fatal(err)
	}
	if err := <-done; err != nil {
		t.Fatal(err)
	}
	if c.Snapshot().Available {
		t.Fatal("service still available after stop")
	}
	next, err := Open(m.config)
	if err != nil {
		t.Fatal(err)
	}
	defer next.Close()
	tick(next)
	serveFixture(t, next)
	state := c.Snapshot()
	if !state.Available || state.ActiveCount != 0 || len(state.Recordings) != 1 ||
		state.Recordings[0].Reason != "stopped by user via compact player" {
		t.Fatal(state)
	}
	if _, path, err := c.RecordingPath(state.Recordings[0].ID); err != nil || path == "" {
		t.Fatal(path, err)
	}
	if err := StopIdle(dir); err != nil {
		t.Fatal(err)
	}
}

func TestServiceBoundary(t *testing.T) {
	privateRuntime(t)
	m, _, _ := engineFixture(t)
	dir := m.config.DataDir
	path, err := recorderSocket(dir, true)
	if err != nil {
		t.Fatal(err)
	}
	if err = os.WriteFile(path, []byte("preserve"), 0600); err != nil {
		t.Fatal(err)
	}
	if err = Serve(t.Context(), m, dir); err == nil {
		t.Fatal("replaced non-socket")
	}
	if err = os.Remove(path); err != nil {
		t.Fatal(err)
	}
	serveFixture(t, m)
	info, err := os.Lstat(path)
	if err != nil || info.Mode().Perm() != 0600 {
		t.Fatal(info, err)
	}
	client := remoteStore{dir}
	conn, err := client.connect()
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	if err = json.NewEncoder(conn).Encode(serviceRequest{Version: serviceProtocol + 1, Action: "stopIdle"}); err != nil {
		t.Fatal(err)
	}
	var reply serviceReply
	if err = readServiceMessage(conn, replyLimit, &reply); err != nil || reply.Error != ErrServiceProtocol.Error() {
		t.Fatal(err, reply)
	}
	if err = client.command(serviceRequest{Action: "setSettings"}); err == nil {
		t.Fatal("missing settings accepted")
	}
	if err = client.command(serviceRequest{Action: "stopIdle", Value: strings.Repeat("a", requestLimit)}); err == nil {
		t.Fatal("oversized request accepted")
	}
	if err = readServiceMessage(strings.NewReader("{}\n"), 2, &reply); err == nil {
		t.Fatal("unbounded message")
	}
	if !client.Snapshot().Available {
		t.Fatal("malformed request stopped service")
	}
	if err = os.Chmod(filepath.Dir(path), 0755); err != nil {
		t.Fatal(err)
	}
	if client.Snapshot().Available {
		t.Fatal("insecure runtime accepted")
	}
}

func TestServiceHungRecorderTimeout(t *testing.T) {
	privateRuntime(t)
	m, _, _ := engineFixture(t)
	serveFixture(t, m)
	c := remoteStore{m.config.DataDir}
	// A connected client stalling before its request holds the single reader.
	conn, err := c.connect()
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	started := time.Now()
	if s := c.Snapshot(); s.Error == "" || s.Available || time.Since(started) > time.Second {
		t.Fatal(s, time.Since(started))
	}
	conn.Close()
	if s := c.Snapshot(); !s.Available {
		t.Fatal(s)
	}
}

func TestLoginTeamSchedule(t *testing.T) {
	privateRuntime(t)
	m, _, _ := engineFixture(t)
	serveFixture(t, m)
	c := Remote(m.config.DataDir)
	s := teamRule()
	if err := c.TeamSchedule(c.Snapshot().Revision, s); err != nil {
		t.Fatal(err)
	}
	snap := c.Snapshot()
	if len(snap.Schedules) != 1 || snap.Schedules[0].TeamGame != s.TeamGame || len(snap.Schedules[0].TeamIDs) != 2 {
		t.Fatal("missing ownership")
	}
	if err := c.TeamCancel(snap.Revision, s.ID); err != nil {
		t.Fatal(err)
	}
	if len(c.Snapshot().Schedules) != 0 {
		t.Fatal("rule not canceled")
	}
}
