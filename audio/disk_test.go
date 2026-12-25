package main

import (
	"bytes"
	"os"
	"path/filepath"
	"strconv"
	"testing"
	"time"
)

func diskPlayer(t *testing.T, seconds int) *Player {
	t.Helper()
	// Cleanup runs in reverse order. Close the player (and its exclusive
	// Windows rewind handle) before TempDir removes the directory.
	dir := t.TempDir()
	p := newTestPlayer(t, seconds)
	if err := p.UseDiskHistory(dir); err != nil {
		t.Fatal(err)
	}
	return p
}

func TestDiskWrapSeekAndPlayback(t *testing.T) {
	ram, disk := newTestPlayer(t, 23), diskPlayer(t, 23)
	for _, p := range []*Player{ram, disk} {
		p.EnableWaveform()
		p.paused = true
		feed(t, p, 73)
		p.paused = false
	}
	info, err := disk.disk.file.Stat()
	if err != nil || info.Size() != int64(len(disk.packets.pages)*pageBytes) {
		t.Fatal(info, err)
	}
	var a, b [97]uint16
	ram.waveform(a[:])
	disk.waveform(b[:])
	if a != b {
		t.Fatal("waveform changed")
	}
	for _, pos := range []int64{50 * Rate, 12*pageSize*block - 117, 68*Rate + 19, 51 * Rate, 71 * Rate} {
		compareDiskPlayback(t, ram, disk, pos, 90*block)
	}
	disk.Close()
	if _, err = disk.disk.file.Stat(); err == nil {
		t.Fatal("leaked rewind descriptor")
	}
}

func TestDiskFailure(t *testing.T) {
	p := newTestPlayer(t, 10)
	path := filepath.Join(t.TempDir(), "file")
	if err := os.WriteFile(path, nil, 0600); err != nil {
		t.Fatal(err)
	}
	if p.UseDiskHistory(path) == nil || p.disk != nil {
		t.Fatal("invalid cache accepted")
	}
	feed(t, p, 7)
	assertAudible(t, p, 0)

	q := diskPlayer(t, 20)
	q.disk.file.Close()
	feed(t, q, 25)
	if !q.disk.failed {
		t.Fatal("missing fallback")
	}
	assertAudible(t, q, 5*Rate)
}

func assertAudible(t *testing.T, p *Player, pos int64) {
	t.Helper()
	seekFrame(p, pos)
	var out [4 * block]byte
	p.Render(out[:])
	if bytes.Equal(out[:], make([]byte, len(out))) {
		t.Fatal("silence after recovery", pos)
	}
}

func TestDiskReadFailureReturnsLive(t *testing.T) {
	p := diskPlayer(t, 30)
	feed(t, p, 21)
	p.disk.file.Close()
	seekFrame(p, 11*Rate)
	deadline := time.Now().Add(time.Second)
	for {
		end, pos, _ := p.Stats()
		if end == pos {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("stuck on unreadable page")
		}
		time.Sleep(time.Millisecond)
	}
	if p.HistoryFloor() != 21*Rate {
		t.Fatal("discarded audio still available")
	}
	feed(t, p, 8)
	assertAudible(t, p, 21*Rate)
}

// Exercise an active producer wrapping the file while the callback
// reads previously spilled packets.
func TestDiskConcurrentWrap(t *testing.T) {
	p := diskPlayer(t, 30)
	feed(t, p, 35)
	seekFrame(p, 16*Rate)
	done := make(chan error, 1)
	go func() {
		var pcm stereo
		for range 10 * Rate / block {
			if err := p.Append(pcm[:]); err != nil {
				done <- err
				return
			}
		}
		done <- nil
	}()
	defer func() {
		if err := <-done; err != nil {
			t.Error(err)
		}
	}()
	var out [4 * block]byte
	deadline := time.Now().Add(5 * time.Second)
	for {
		p.Render(out[:])
		_, _, played := p.Stats()
		if played >= 8*Rate {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("concurrent read stalled")
		}
		time.Sleep(100 * time.Microsecond)
	}
	if p.HistoryFloor() != 0 {
		t.Fatal("valid history discarded")
	}
}

// A full-length damaged page must trigger the same recovery as a short read.
func TestDiskDamagedPageRecovery(t *testing.T) {
	for _, damage := range []string{"zeroed", "short"} {
		t.Run(damage, func(t *testing.T) {
			p := diskPlayer(t, 30)
			feed(t, p, 24)
			// The second page is cold and covers 5.12–10.24 seconds.
			f := p.disk.file
			if damage == "zeroed" {
				if _, err := f.WriteAt(make([]byte, pageBytes), int64(pageBytes)); err != nil {
					t.Fatal(err)
				}
			} else if err := f.Truncate(int64(pageBytes) + 73); err != nil {
				t.Fatal(err)
			}
			seekFrame(p, 7*Rate)
			deadline := time.Now().Add(time.Second)
			for p.HistoryFloor() == 0 {
				if time.Now().After(deadline) {
					t.Fatal("damaged page stalled playback")
				}
				time.Sleep(time.Millisecond)
			}
			if end, pos, _ := p.Stats(); end != 24*Rate || pos != end || p.HistoryFloor() != end {
				t.Fatal("did not return live", end, pos, p.HistoryFloor())
			}
			feed(t, p, 8)
			assertAudible(t, p, 24*Rate)
			feed(t, p, 30)
			assertAudible(t, p, 32*Rate)
		})
	}
}

// Even a valid checksum from a replacement page cannot satisfy an old
// request once the producer has reused that physical slot.
func TestDiskRejectsRecycledSlot(t *testing.T) {
	p := diskPlayer(t, 30)
	feed(t, p, 44)
	data := make([]byte, pageBytes)
	p.mu.Lock()
	defer p.mu.Unlock()
	if err := p.readPage(0, data); err == nil {
		t.Fatal("read newer audio for expired request")
	}
	if err := p.readPage(int64(len(p.packets.pages)), data); err != nil {
		t.Fatal(err)
	}
}

// Run explicitly with A_SPORTS_APP_DISK_SOAK=1 and TMPDIR on the filesystem to
// exercise. Encode the same varying PCM twice so one ring cannot affect
// the oracle. Include the extra slots in the disk ring in every revolution.
func TestDiskFullRingSoak(t *testing.T) {
	turns, err := strconv.Atoi(os.Getenv("A_SPORTS_APP_DISK_SOAK"))
	if err != nil || turns < 1 {
		t.Skip("set A_SPORTS_APP_DISK_SOAK=1 to encode 30 minutes of stereo twice")
	}
	ram, disk := newTestPlayer(t, Seconds), diskPlayer(t, Seconds)
	ram.EnableWaveform()
	disk.EnableWaveform()
	const stride = pageSize * block
	slots := int64(len(disk.packets.pages))
	var pcm stereo
	var phase uint32
	start := time.Now()

	// Drift across page boundaries, including over an entire extra page.
	for turn := int64(1); turn <= int64(turns); turn++ {
		target := turn * (slots*stride + 23*block)
		for pos, _, _ := ram.Stats(); pos < target; pos += block {
			step := uint32(173+pos/block%1081) * uint32((1<<32)/Rate)
			for i := range block {
				phase += step
				v := int16(phase>>16) / 2
				pcm[2*i], pcm[2*i+1] = v, -v
			}
			if err := ram.Append(pcm[:]); err != nil {
				t.Fatal(err)
			}
			if err := disk.Append(pcm[:]); err != nil {
				t.Fatal(err)
			}
		}
		size, err := disk.disk.file.Stat()
		if err != nil {
			t.Fatal(err)
		}
		if size.Size() != slots*int64(pageBytes) {
			t.Fatal("cache size", size.Size())
		}
		disk.mu.Lock()
		failed := disk.disk.failed
		resident := 0
		for _, p := range disk.packets.pages {
			if p != nil {
				resident++
			}
		}
		disk.mu.Unlock()
		if failed || resident > 1 || disk.HistoryFloor() != 0 {
			t.Fatal("unexpected fallback", failed, resident)
		}
		var a, b [311]uint16
		ram.waveform(a[:])
		disk.waveform(b[:])
		if a != b {
			t.Fatal("waveform changed")
		}
		first := target - Seconds*Rate
		if disk.first() != first {
			t.Fatal("retained window", disk.first(), first)
		}
		compareStoredWindow(t, ram, disk, first, target)
		// Cover the oldest available frame, a cold unaligned page boundary
		// and the exact handoff to the uncompressed tail.
		mid := (first + Seconds*Rate/2) / stride * stride
		for _, pos := range []int64{first, mid - 117, target - recent - 503} {
			compareDiskPlayback(t, ram, disk, pos, Rate)
		}
		t.Logf("audio_seconds=%.2f bytes=%d elapsed=%s", float64(target)/Rate, size.Size(), time.Since(start).Round(time.Millisecond))
	}
}

// Compare every retained packet, including decoder preroll, without
// materializing a second copy of either ring or using the playback cache.
func compareStoredWindow(t *testing.T, ram, disk *Player, first, end int64) {
	t.Helper()
	disk.mu.Lock()
	defer disk.mu.Unlock()
	if ram.tail != disk.tail {
		t.Fatal("live PCM differs")
	}
	var raw [pageBytes]byte
	for i := max(int64(0), first/block-preroll); i < end/block; {
		page := i / pageSize
		data := disk.packets.pages[page%int64(len(disk.packets.pages))]
		if data == nil {
			if err := disk.readPage(page, raw[:]); err != nil {
				t.Fatal("reading retained page", page, err)
			}
		}
		for ; i < end/block && i/pageSize == page; i++ {
			offset := i % pageSize
			start := offset * int64(len(packet{}))
			got := raw[start : start+int64(len(packet{}))]
			if data != nil {
				got = data[offset][:]
			}
			if !bytes.Equal(got, ram.packets.at(i)[:]) {
				t.Fatal("packet differs", i)
			}
		}
	}
}

// Compare only rendered frames. A cold callback can return silence while
// waiting for read-ahead but must not advance past any audio.
func compareDiskPlayback(t *testing.T, ram, disk *Player, pos, frames int64) {
	t.Helper()
	for _, p := range []*Player{ram, disk} {
		seekFrame(p, pos)
		if _, at, _ := p.Stats(); at != pos {
			t.Fatal("seek clamped", pos, at)
		}
	}
	deadline := time.Now().Add(3 * time.Second)
	var x, y [4 * block]byte
	for frames > 0 {
		_, _, before := disk.Stats()
		disk.Render(y[:4*min(block, frames)])
		_, _, after := disk.Stats()
		n := after - before
		if n == 0 {
			if time.Now().After(deadline) {
				t.Fatal("stalled", pos, frames)
			}
			time.Sleep(time.Millisecond)
			continue
		}
		ram.Render(x[:4*n])
		if !bytes.Equal(x[:4*n], y[:4*n]) {
			t.Fatal("sample mismatch", pos, frames)
		}
		frames -= n
	}
}

func TestDiskRecyclesOnlyEvictedPages(t *testing.T) {
	p := diskPlayer(t, 30)
	var pcm stereo
	var first *packetPage
	for i := range 4*pageSize + 1 {
		p.cursor = p.end
		pcm[0] = int16(i)
		if err := p.Append(pcm[:]); err != nil {
			t.Fatal(err)
		}
		if i == 0 {
			first = p.packets.pages[0]
		}
	}
	if p.packets.pages[4] != first {
		t.Fatal("evicted page not reused")
	}
	// The newest page is still filling. Each of the three preceding
	// pages must remain independently available to the playback callback.
	var raw [pageBytes]byte
	for n := int64(1); n <= 3; n++ {
		page := p.page(n)
		if page == nil || page == first {
			t.Fatal("lost a playback page", n)
		}
		if _, err := p.disk.file.ReadAt(raw[:], n*int64(pageBytes)); err != nil {
			t.Fatal(err)
		}
		for i := range page {
			if !bytes.Equal(page[i][:], raw[i*len(packet{}):(i+1)*len(packet{})]) {
				t.Fatal("cached packet changed", n, i)
			}
		}
	}
}
