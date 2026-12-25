package recording

import "testing"

func TestLoginRecorderGrowingProgress(t *testing.T) {
	privateRuntime(t)
	m, _, _ := engineFixture(t)
	row := growingFixture(t, m)
	serveFixture(t, m)
	c := Remote(m.config.DataDir)
	active, path, err := c.GrowingPath(row.ID)
	if err != nil || path == "" || active.GrowingFrames != 8*48000 || active.Playable {
		t.Fatal(active, path, err)
	}
	if err := c.SetGrowingProgress(row.ID, 1.25); err != nil {
		t.Fatal(err)
	}
	if err := c.AddBookmark(row.ID, Bookmark{Name: "00:01", Position: 1.25}); err != nil {
		t.Fatal(err)
	}
	if got := c.Snapshot().Recordings[0]; got.ResumePosition != 1.25 || got.GrowingFrames != active.GrowingFrames || got.Playable || len(got.Bookmarks) != 1 || got.Bookmarks[0].Position != 1.25 {
		t.Fatal(got)
	}
}
