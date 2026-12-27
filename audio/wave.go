package main

// Peak measures both stereo channels, including the full negative range.
func Peak(pcm []int16) uint16 {
	var peak int
	for _, v := range pcm {
		peak = max(peak, int(v), -int(v))
	}
	return uint16(peak)
}

// EnableWaveform opts a graphical player into one peak per 20 ms packet.
func (p *Player) EnableWaveform() {
	p.mu.Lock()
	defer p.mu.Unlock()
	if p.peaks == nil {
		if p.liveOnly {
			p.peaks = []uint16{}
		} else {
			p.peaks = make([]uint16, p.packets.slots)
		}
	}
}

// A non-nil empty slice requests peaks once there is a timeline. While
// the live backlog fits in tail, it already contains every retained sample.
// Rebuild at most two seconds on Pause, rewind enable or an input burst,
// before the producer can overwrite any of those samples. Caller holds mu.
func (p *Player) restorePeaks() {
	if p.peaks == nil || len(p.peaks) != 0 {
		return
	}
	p.peaks = make([]uint16, p.packets.slots)
	for i := max(0, p.end-recent, p.first()) / block; i < p.end/block; i++ {
		offset := 2 * (i * block % recent)
		p.peaks[i%p.packets.slots] = Peak(p.tail[offset : offset+2*block])
	}
}

// Called under mu for the same window as the cursor and duration.
func (p *Player) waveform(bins []uint16) {
	if p.peaks == nil || p.end == 0 {
		return
	}
	p.restorePeaks()
	first := p.first() / block
	if first >= p.end/block {
		return
	}
	count := int(p.end/block - first)
	for i := range bins {
		start, end := i*count/len(bins), (i+1)*count/len(bins)
		offset := int((first + int64(start)) % int64(len(p.peaks)))
		size := max(1, end-start)
		n := min(len(p.peaks)-offset, size)
		var peak uint16
		for _, v := range p.peaks[offset : offset+n] {
			peak = max(peak, v)
		}
		for _, v := range p.peaks[:size-n] {
			peak = max(peak, v)
		}
		bins[i] = peak
	}
}
