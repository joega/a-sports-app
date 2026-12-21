package main

import (
	"bytes"
	"encoding/binary"
	"testing"
	"time"
)

func TestSyncDelayBurstAndPartialCallback(t *testing.T) {
	p := newTestPlayer(t, 5)
	p.setSyncDelay(101)
	feed(t, p, 1)
	if !p.holdingSyncDelayLocked() {
		t.Fatal("a burst satisfied the delay without waiting")
	}
	out := bytes.Repeat([]byte{0xff}, 4*Rate/10)
	p.Render(out)
	if !bytes.Equal(out, make([]byte, len(out))) || p.cursor != 0 || p.played != 0 || p.rebuffering {
		t.Fatal("holding advanced playback or signalled starvation")
	}
	p.setSyncDelay(101)
	p.Render(out)
	for i := range len(out) / 4 {
		var want int16
		if i >= Rate/1000 {
			want = tone(i - Rate/1000)
		}
		if got := int16(binary.LittleEndian.Uint16(out[4*i:])); got != want {
			t.Fatalf("frame %d = %d, want %d", i, got, want)
		}
	}
	if p.holdingSyncDelayLocked() || p.played != 99*Rate/1000 || p.cursor != p.played {
		t.Fatal("incorrect audible sample count", p.cursor, p.played)
	}
}

func TestSyncDelayChangesPreserveRewindAndPause(t *testing.T) {
	p := newTestPlayer(t, 10)
	feed(t, p, 8)
	p.seekLocked(Rate)
	p.setSyncDelay(3000)
	p.Render(make([]byte, 4*Rate))
	p.setSyncDelay(500)
	if p.cursor != Rate+Rate/2 || p.holdingSyncDelayLocked() || p.played != 0 {
		t.Fatal("skipped more than the applied delay", p.cursor)
	}
	p.paused = true
	p.setSyncDelay(0)
	p.Render(make([]byte, 4*Rate))
	if p.cursor != Rate+Rate/2 || p.played != 0 {
		t.Fatal("delay change moved a paused cursor")
	}
	p.paused = false
	p.Render(make([]byte, 4*block))
	if p.cursor != 2*Rate+block || p.played != block {
		t.Fatal("lost rewind offset on resume", p.cursor)
	}
	p.setSyncDelay(1500)
	p.seekLocked(p.end)
	if p.cursor != p.end-3*Rate/2 {
		t.Fatal("seek exceeded delayed edge")
	}
	p.rebuffering = true
	p.goLiveLocked()
	if p.cursor != p.end-3*Rate/2-Rate/8 || p.rebuffering || p.holdingSyncDelayLocked() {
		t.Fatal("Go Live did not restore the delayed edge")
	}
	p.setSyncDelay(0)
	if p.cursor != p.end-Rate/8 {
		t.Fatal("removed jitter headroom")
	}
}

func TestSyncDelayLiveOnly(t *testing.T) {
	p := newTestPlayer(t, Seconds)
	p.configureRewind(0)
	p.setSyncDelay(maxSyncDelayMs)
	feed(t, p, 31)
	if !p.liveOnly || p.deferred || p.cursor != 0 || p.disk != nil {
		t.Fatal("did not retain the outstanding live-only audio")
	}
	out := make([]byte, 4*Rate)
	for range 30 {
		p.Render(out)
	}
	if p.cursor != 0 || p.played != 0 {
		t.Fatal("maximum delay was shortened")
	}
	p.Render(out)
	if p.cursor != Rate || bytes.Equal(out, make([]byte, len(out))) {
		t.Fatal("lost the start of the compressed backlog")
	}
	p.setSyncDelay(0)
	if err := p.Append(make([]int16, 2*block)); err != nil {
		t.Fatal(err)
	}
	if !p.deferred || p.cursor != 31*Rate {
		t.Fatal("did not return to PCM-only playback")
	}
}

func TestSyncDelayShortCallback(t *testing.T) {
	p := newTestPlayer(t, 5)
	p.setSyncDelay(500)
	feed(t, p, 1)
	p.Render(make([]byte, 4*(Rate+1)))
	if !p.rebuffering || p.played != Rate/2 || p.cursor != Rate/2 {
		t.Fatal("drained the delayed edge during jitter")
	}
	if err := p.Append(make([]int16, 2*block)); err != nil {
		t.Fatal(err)
	}
	p.Render(make([]byte, 4*block))
	if !p.rebuffering || p.cursor != Rate/2 {
		t.Fatal("counted reserved audio as fresh buffer")
	}
	feed(t, p, 1)
	p.Render(make([]byte, 4*block))
	if p.rebuffering || p.cursor != Rate/2+block {
		t.Fatal("did not resume after jitter")
	}
}

func TestSyncDelayGoLiveOnColdDiskPage(t *testing.T) {
	p := diskPlayer(t, 30)
	feed(t, p, 21)
	p.setSyncDelay(9000)
	p.mu.Lock()
	p.goLiveLocked()
	p.mu.Unlock()
	want := int64(12*Rate - Rate/8)
	out := make([]byte, 4*block)
	deadline := time.Now().Add(3 * time.Second)
	for {
		p.Render(out)
		_, cursor, played := p.Stats()
		if played != 0 {
			if played != block || cursor != want+block || bytes.Equal(out, make([]byte, len(out))) {
				t.Fatal("wrong delayed disk playback", cursor, played)
			}
			return
		}
		if cursor != want || time.Now().After(deadline) {
			t.Fatal("cold page lost the delayed position", cursor)
		}
		time.Sleep(time.Millisecond)
	}
}
