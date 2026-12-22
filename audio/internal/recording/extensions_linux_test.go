package recording

import (
	"testing"
	"time"
)

func TestLoginRecorderGameExtension(t *testing.T) {
	privateRuntime(t)
	m, now, _ := engineFixture(t)
	serveFixture(t, m)
	c := Remote(m.config.DataDir)
	s := teamRule()
	s.AutoExtend = true
	if err := c.TeamSchedule(c.Snapshot().Revision, s); err != nil {
		t.Fatal(err)
	}
	*now = now.Add(time.Hour)
	tick(m)
	snap := c.Snapshot()
	row := snap.Recordings[0]
	*now = row.captureEnd().Add(-time.Minute)
	if err := c.GameStatus(snap.Revision, row.ID, GameUpdate{s.TeamGame, "live", timestamp(*now)}); err != nil {
		t.Fatal(err)
	}
	if err := c.ExtendRecording(c.Snapshot().Revision, row.ID, 30); err != nil {
		t.Fatal(err)
	}
	if c.Snapshot().Recordings[0].ExtensionMinutes != 45 {
		t.Fatal("lost login recorder changes")
	}
}
