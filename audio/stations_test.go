package main

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestStationCatalog(t *testing.T) {
	if len(stations) != 121 {
		t.Fatal(len(stations))
	}
	if stations["kfan"] == stations["kfan-plus"] ||
		stations["kjr-am"] == stations["kjr-fm"] || stations["wlw-am"] == stations["wcky-am"] ||
		stations["wepn-am"] == stations["espn-new-york"] || stations["wodc-fm"] == stations["wbns-fm"] {
		t.Fatal("alternate broadcasts must use separate streams")
	}
	for _, id := range []string{"wbur", "talksport", "tsn-690", "wepn-am", "wodc-fm", "wmvp-am", "wpen-fm", "kgb-am", "kjr-fm", "wjfk-fm", "koa-am", "wtam-am", "wlw-am", "wcky-am", "kjr-am", "kabc-am", "wcsx-fm",
		"webn-fm", "wmms-fm", "kbme-am", "wbgg-fm", "winz-am", "waxq-fm", "wdve-fm",
		"wxdx-fm", "kall-am", "knbr-am", "wdae-fm", "wxtb-fm", "kprc-am", "ktrh-am",
		"kilt-am", "kgmz-fm", "wqam-am", "wcco-am", "wtem-am",
		"wbal-am", "wiyy-fm", "kspn-am", "wtmj-am", "wgn-am",
		"wgr-am", "wrfx-fm", "wfnz-fm", "wibc-hd2", "kfnz-fm",
		"krlv-am", "komp-fm", "kvgs-fm", "koas-fm", "wgfx-fm",
		"wprt-fm", "kmvp-fm", "wxos-fm", "ktlk-am", "kmox-am",
		"wdch-fm", "wgrf-fm", "wjr-am", "kfan-plus",
		"writ-fm", "wjxl-am", "kfi-am", "wwl-am", "wbig-fm",
		"kste-am", "wcnn-am", "klaa-am",
		"chqr-am", "ched-am", "cjob-am", "tsn-1200", "ckks-fm",
		"ktck-am", "kkse-fm", "wmfs-fm", "whpt-fm", "woai-am",
		"wygm-am", "wcmc-fm", "wwls-fm", "kzns-fm", "khtk-am",
		"wrcn-fm", "ducks-stream", "sharks-audio", "kpoj-am"} {
		if addr, err := stationURL(id, ""); err != nil || addr == "" {
			t.Fatal(id, err)
		}
	}
	for _, addr := range []string{"", "file:///etc/passwd", "https://x:123456", "http://x:0", "https://x:", "https://user:pwd@example.org/", "https://foo/a b", "http://test/#x", "http://a/" + strings.Repeat("b", 4097-len("http://a/"))} {
		if _, err := stationURL("custom-1", addr); err == nil {
			t.Errorf("accepted %q", addr)
		}
	}
	for _, id := range []string{"weei-fm", "custom-", "custom-a b", "custom-A", "custom-" + strings.Repeat("a", 65)} {
		if _, err := stationURL(id, "https://example.org/feed"); err == nil {
			t.Errorf("accepted %q", id)
		}
	}
}

func TestYakkerStreamLength(t *testing.T) {
	const prefix = "https://example.org/live?station="
	addr := prefix + strings.Repeat("x", 4096-len(prefix))
	if got, err := stationURL("custom-a", addr); err != nil || got != addr {
		t.Fatal("rejected a valid 4096-byte address")
	}
	if validStreamURL(addr[:4095] + "é") {
		t.Fatal("accepted a 4097-byte address")
	}
}

func TestCustomMetadata(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		if req.Header.Get("Icy-MetaData") != "1" {
			t.Error("title not requested")
		}
		w.Header().Set("icy-metaint", "8192")
		w.Write(fixture[:8192])
		w.Write([]byte("\x02StreamTitle='Sunday   Sports';\x00\x00"))
		w.Write(fixture[8192:16384])
		w.(http.Flusher).Flush()
		<-req.Context().Done()
	}))
	defer srv.Close()
	r, err := newRadio(true)
	if err != nil {
		t.Fatal(err)
	}
	defer r.close()
	if err = r.apply(request{Op: "tune", Station: "custom-local", StreamURL: srv.URL, Generation: 1}); err != nil {
		t.Fatal(err)
	}
	awaitSnapshot(t, r, func(s reply) bool { return s.Metadata == "Sunday Sports" && s.Duration > 0 })
	r.apply(request{Op: "stop"})
	if r.snapshot(1, nil).Metadata != "" {
		t.Fatal("stale program")
	}
}

func TestRewindSettings(t *testing.T) {
	h := newTestPlayer(t, Seconds)
	r := radio{output: &player{}, history: h, rewind: 30}
	set := func(minutes int) {
		t.Helper()
		if err := r.apply(request{Op: "rewind", Rewind: &minutes}); err != nil {
			t.Fatal(err)
		}
	}
	bad := 99
	if r.apply(request{Op: "rewind", Rewind: &bad}) == nil {
		t.Fatal("accepted unsupported duration")
	}
	set(0)
	out := make([]byte, Rate*4)
	for range 6 {
		feed(t, h, 1)
		h.Render(out)
	}
	if !h.deferred || r.snapshot(1, nil).Duration != 0 {
		t.Fatal("live playback retained history")
	}
	r.apply(request{Op: "pause"})
	feed(t, h, 5)
	if s := r.snapshot(1, nil); s.Duration != 5000 || s.Position != 0 || h.capacity != 15*60*Rate {
		t.Fatalf("temporary rewind: %+v", s)
	}
	r.apply(request{Op: "play"})
	h.Render(out)
	if h.cursor != 7*Rate {
		t.Fatal("lost pause point")
	}
	r.apply(request{Op: "live"})
	if !h.liveOnly || r.snapshot(1, nil).Duration != 0 {
		t.Fatal("go live retained temporary buffer")
	}
	set(30)
	if s := r.snapshot(1, nil); s.Duration != 125 || s.Position != 0 {
		t.Fatal("restored discarded temporary history", s.Duration, s.Position)
	}
	h.end = 20 * 60 * Rate
	h.cursor = 12 * 60 * Rate
	h.paused = true
	set(15)
	if h.cursor != 12*60*Rate || h.first() != 5*60*Rate || !h.paused {
		t.Fatal("lost paused cursor")
	}
	set(5)
	if h.cursor != 15*60*Rate || h.first() != 15*60*Rate {
		t.Fatal("expired cursor")
	}
	set(30)
	if h.first() != 15*60*Rate {
		t.Fatal("expired history reappeared")
	}
}
