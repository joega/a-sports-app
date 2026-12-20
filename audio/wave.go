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
		p.peaks = make([]uint16, p.packets.slots)
	}
}

// Called under mu for the same window as the cursor and duration.
func (p *Player) waveform(bins []uint16) {
	if len(p.peaks) == 0 || p.end == 0 {
		return
	}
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
