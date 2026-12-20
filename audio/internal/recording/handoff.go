package recording

import "errors"

var ErrRecorderBusy = errors.New("A recording is still active. Wait for it to finish before switching recorders.")

func (m *Manager) CloseIdle() error { return m.closeIdle(nil) }

// Reserve shutdown under the same lock that starts due jobs. Remove the
// listener before releasing the index lock so a new owner can bind safely.
func (m *Manager) closeIdle(detach func()) error {
	m.mu.Lock()
	if len(m.jobs) != 0 {
		m.mu.Unlock()
		return ErrRecorderBusy
	}
	m.closed = true
	m.handoff = true
	m.mu.Unlock()
	if detach != nil {
		detach()
	}
	return m.Close()
}
