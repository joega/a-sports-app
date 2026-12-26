package main

const maxSyncDelayMs = 30_000

// Count delay in output frames, separately from the encoder's lookahead
// and from any backlog caused by pausing, rewinding or bursty input.
func (p *Player) setSyncDelay(ms int) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.setSyncDelayLocked(ms)
}

func (p *Player) setSyncDelayLocked(ms int) {
	p.syncDelay = int64(min(max(ms, 0), maxSyncDelayMs)) * Rate / 1000
	if !p.paused {
		p.trimSyncDelayLocked()
	}
}

// Leave a paused cursor untouched until playback resumes. Edits while
// paused can cancel each other without ever skipping a sample.
func (p *Player) trimSyncDelayLocked() {
	if p.syncApplied > p.syncDelay {
		p.cursor += max(0, min(p.syncApplied, p.end-p.cursor)-p.syncDelay)
		p.syncApplied = p.syncDelay
		p.warm()
	}
}

func (p *Player) holdingSyncDelayLocked() bool {
	return p.syncApplied < p.syncDelay || p.syncDelay > 0 && p.end-p.cursor <= p.syncDelay
}

// An explicit seek supersedes pending delay changes. Credit only the
// delay actually available when the station has just started.
func (p *Player) seekLocked(position int64) {
	p.cursor = max(p.first(), min(position, p.end-p.syncDelay))
	p.syncApplied = min(p.syncDelay, p.end-p.cursor)
	p.rebuffering = false
	p.warm()
}

func (p *Player) liveTargetLocked() int64 {
	// Keep the usual 125 ms of headroom for input jitter.
	return p.end - p.syncDelay - Rate/8
}

func (p *Player) goLiveLocked() {
	p.seekLocked(p.liveTargetLocked())
}
