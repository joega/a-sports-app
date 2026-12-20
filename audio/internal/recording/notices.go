package recording

import (
	"context"
	"os/exec"
	"runtime"
	"time"
)

// Adapted from Yakker tools/desktop/notices.go. Only fixed event names can
// reach the desktop, even when the library has detailed reasons or titles.
const noticeBody = "Open Recordings in A Sports App for details."

func sendNotice(ctx context.Context, title string) error {
	return exec.CommandContext(ctx, "notify-send", "--app-name=A Sports App", "--", title, noticeBody).Run()
}

type noticeState struct {
	status   string
	send     func(context.Context, string) error
	previous map[string]string
	revision int64
	active   int
	failed   bool
	queue    chan string
}

func (m *Manager) resetNoticesLocked() {
	n := &m.notices
	if n.queue != nil {
		close(n.queue)
	}
	*n = noticeState{send: n.send, status: "off"}
	if !m.options.NotifyStarts && !m.options.NotifyOutcomes {
		return
	}
	n.status = "unavailable"
	if runtime.GOOS != "linux" {
		return
	}
	if _, err := exec.LookPath("notify-send"); err != nil {
		return
	}
	n.status = "ready"
	n.queue = make(chan string, 5)
	m.syncNoticesLocked() // baseline only, never replay library history
	go m.deliverNotices(n.queue, n.send)
}

// Called with the manager lock. Compare only durable statuses and activity,
// without probing files or consuming Updates shared with the UI/service.
func (m *Manager) syncNoticesLocked() {
	n := &m.notices
	if n.queue == nil {
		return
	}
	failed := m.err != ""
	if n.previous != nil && n.revision == m.state.Revision && n.active == len(m.jobs) && n.failed == failed {
		return
	}
	next := make(map[string]string, len(m.state.Recordings))
	for _, r := range m.state.Recordings {
		// The index is committed before the encoder starts. A failed launch
		// should generate just one failure, never a false start notification.
		if r.Status == "recording" && m.jobs[r.ID] == nil {
			continue
		}
		next[r.ID] = r.Status
		if n.previous == nil || n.previous[r.ID] == r.Status {
			continue
		}
		if title := noticeTitle(n.previous[r.ID], r.Status, m.options); title != "" {
			n.enqueue(title)
		}
	}
	if n.previous != nil && m.options.NotifyOutcomes && failed && !n.failed {
		n.enqueue("Recordings need attention")
	}
	n.previous, n.revision, n.active, n.failed = next, m.state.Revision, len(m.jobs), failed
}

func noticeTitle(old, status string, opts RecorderOptions) string {
	if status == "recording" && opts.NotifyStarts {
		return "Recording started"
	}
	if opts.NotifyOutcomes {
		switch status {
		case "complete":
			return "Recording finished"
		case "partial":
			if old != "missing" {
				return "Partial recording saved"
			}
		case "missed":
			return "Recording missed"
		case "error":
			return "Recording failed"
		}
	}
	return ""
}

func (n *noticeState) enqueue(title string) {
	select {
	case n.queue <- title:
	default:
	}
}

// A slow or absent desktop must never stall a capture or grow an unbounded
// queue when the scheduler catches up after a long absence.
func (m *Manager) deliverNotices(queue chan string, send func(context.Context, string) error) {
	for {
		select {
		case <-m.stop:
			return
		case title, ok := <-queue:
			if !ok {
				return
			}
			m.mu.Lock()
			current := !m.closed && m.notices.queue == queue
			m.mu.Unlock()
			if !current {
				return
			}
			ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
			err := send(ctx, title)
			cancel()
			status := "ready"
			if err != nil {
				status = "unavailable"
			}
			m.mu.Lock()
			if !m.closed && m.notices.queue == queue && m.notices.status != status {
				m.notices.status = status
				m.notify()
			}
			m.mu.Unlock()
		}
	}
}
