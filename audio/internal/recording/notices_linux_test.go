package recording

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestPrivateRecorderNotices(t *testing.T) {
	m, _, _ := engineFixture(t)
	dir := t.TempDir()
	t.Setenv("PATH", dir)
	if err := os.WriteFile(filepath.Join(dir, "notify-send"), []byte("#!/bin/sh\nexit 1\n"), 0700); err != nil {
		t.Fatal(err)
	}
	got := make(chan string, 10)
	m.notices.send = func(ctx context.Context, title string) error { got <- title; return nil }
	expect := func(want string) {
		t.Helper()
		select {
		case title := <-got:
			if title != want {
				t.Fatalf("got %q, want %q", title, want)
			}
		case <-time.After(2 * time.Second):
			t.Fatalf("missing %q", want)
		}
	}
	m.SetOptions(RecorderOptions{NotifyStarts: true, NotifyOutcomes: true})
	r := rule("sensitive")
	r.StationName = "Private station"
	if err := m.StartNow(m.Snapshot().Revision, r, time.Minute); err != nil {
		t.Fatal(err)
	}
	expect("Recording started")
	tick(m)
	m.mu.Lock()
	m.fail(errors.New("a private error about the game"))
	m.notify()
	m.mu.Unlock()
	expect("Recordings need attention")
	m.startCapture = func(context.Context, CaptureOptions) (captureJob, error) {
		return nil, errors.New("private encoder failure")
	}
	if err := m.StartNow(m.Snapshot().Revision, rule("another"), time.Minute); err != nil {
		t.Fatal(err)
	}
	expect("Recording failed")
	m.SetOptions(RecorderOptions{NotifyOutcomes: true})
	m.mu.Lock()
	m.fail(errors.New("another private error"))
	m.mu.Unlock()
	expect("Recordings need attention")
	m.SetOptions(RecorderOptions{})
	if m.Snapshot().Notifications != "off" {
		t.Fatal("notifications remained enabled")
	}
}

func TestPrivateNoticeCategories(t *testing.T) {
	for status, want := range map[string]string{"complete": "Recording finished", "partial": "Partial recording saved", "missed": "Recording missed", "error": "Recording failed"} {
		if noticeTitle("", status, RecorderOptions{NotifyStarts: true}) != "" || noticeTitle("", status, RecorderOptions{NotifyOutcomes: true}) != want {
			t.Fatal(status)
		}
	}
	if noticeTitle("missing", "partial", RecorderOptions{NotifyOutcomes: true}) != "" || noticeTitle("", "recording", RecorderOptions{NotifyOutcomes: true}) != "" {
		t.Fatal("unexpected notification")
	}
}
