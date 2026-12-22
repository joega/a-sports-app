package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"
)

func TestStationCheckInput(t *testing.T) {
	for _, input := range []string{
		"", "null", "[]", "{}",
		`{"stationId":"weei-fm"} {}`,
		`{"stationId":"weei-fm","stationId":"wbz-fm"}`,
		`{"stationId":"weei-fm","streamUrl":null}`,
		`{"stationId":"weei-fm","streamUrl":"http://127.0.0.1/secret"}`,
		`{"stationId":"weei-fm","extra":1}`,
		`{"stationId":"weei-fm"}` + strings.Repeat(" ", 8192),
		`{"stationId":"custom-1"}`,
		`{"stationId":"custom-1","streamUrl":"file:///secret"}`,
		`{"stationId":"custom-1","streamUrl":"https://user:secret@localhost"}`,
		`{"stationId":"https://private/secret"}`,
	} {
		result := checkStation(strings.NewReader(input), time.Second)
		if result.Status != "invalid" || strings.Contains(result.StationID, "secret") {
			t.Fatalf("invalid request returned %+v", result)
		}
	}
}

func TestStationCheck(t *testing.T) {
	ts, err := os.ReadFile("testdata/tone.ts")
	if err != nil {
		t.Fatal(err)
	}
	closed := make(chan struct{})
	mux := http.NewServeMux()
	mux.HandleFunc("/secret", func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, "/mp3", http.StatusFound)
	})
	mux.HandleFunc("/mp3", func(w http.ResponseWriter, r *http.Request) {
		if r.Referer() != "" || r.Header.Get("Icy-MetaData") != "0" {
			t.Error("unexpected referer or metadata request")
		}
		w.Write(fixture[:30000])
	})
	mux.HandleFunc("/continuous", func(w http.ResponseWriter, r *http.Request) {
		w.Write(fixture[:30000])
		w.(http.Flusher).Flush()
		<-r.Context().Done()
		close(closed)
	})
	mux.HandleFunc("/timeout", func(w http.ResponseWriter, r *http.Request) { <-r.Context().Done() })
	mux.HandleFunc("/html", func(w http.ResponseWriter, r *http.Request) { fmt.Fprint(w, "<html>secret</html>") })
	mux.HandleFunc("/audio.ts", func(w http.ResponseWriter, r *http.Request) { w.Write(ts) })
	mux.HandleFunc("/list/{path}", func(w http.ResponseWriter, r *http.Request) {
		fmt.Fprintf(w, "#EXTM3U\n#EXT-X-TARGETDURATION:1\n#EXTINF:0.6,\n/%s\n#EXT-X-ENDLIST\n", r.PathValue("path"))
	})
	for _, code := range []int{401, 403, 451, 503} {
		mux.HandleFunc(fmt.Sprintf("/%d", code), func(w http.ResponseWriter, r *http.Request) { http.Error(w, "secret", code) })
	}
	server := httptest.NewServer(mux)
	defer server.Close()
	t.Setenv("A_SPORTS_APP_WEEI_URL", server.URL+"/mp3")
	if result := checkStation(strings.NewReader(`{"stationId":"weei-fm"}`), time.Second); result != (stationCheckResult{"weei-fm", "ok"}) {
		t.Fatal(result)
	}
	for path, want := range map[string]string{
		"secret?token=secret": "ok", "list/audio.ts": "ok", "continuous": "ok", "timeout": "timeout",
		"html": "unsupported", "401": "restricted", "403": "restricted", "451": "restricted",
		"list/403": "restricted", "503": "unavailable", "missing": "unavailable",
	} {
		t.Run(path, func(t *testing.T) {
			input := fmt.Sprintf(`{"stationId":"custom-1","streamUrl":"%s/%s"}`, server.URL, path)
			limit := 2 * time.Second
			if want == "timeout" {
				limit = 100 * time.Millisecond
			}
			result := checkStation(strings.NewReader(input), limit)
			raw, err := json.Marshal(result)
			if err != nil || string(raw) != fmt.Sprintf(`{"stationId":"custom-1","status":"%s"}`, want) {
				t.Fatalf("got %s, %v", raw, err)
			}
		})
	}
	select {
	case <-closed:
	case <-time.After(time.Second):
		t.Error("successful check left stream open")
	}
}

func TestLiveStationUnavailable(t *testing.T) {
	r, err := newRadio(true)
	if err != nil {
		t.Fatal(err)
	}
	defer r.close()
	r.failure = errors.New("local rewind failure")
	raw, err := json.Marshal(r.snapshot(0, nil))
	if err != nil || bytes.Contains(raw, []byte("stationUnavailable")) {
		t.Fatal("local failure flagged as stream failure")
	}
	r.history = newTestPlayer(t, 5)
	r.history.failed = true
	r.cancel = func() {}
	r.done = make(chan struct{})
	close(r.done)
	r.tick()
	if s := r.snapshot(0, nil); !s.StationUnavailable || s.State != "error" {
		t.Fatal(s)
	}
	r.apply(request{Op: "stop"})
	if r.snapshot(0, nil).StationUnavailable {
		t.Fatal("stop retained station failure")
	}
}

func TestStationCheckBudget(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		fmt.Fprint(w, "123456")
	}))
	defer server.Close()
	h := playlistCursor{check: &stationCheckBudget{body: io.LimitedReader{N: 10}}}
	for _, want := range []string{"123456", "1234"} {
		res, err := h.fetchRadio(t.Context(), server.URL, false)
		if err != nil {
			t.Fatal(err)
		}
		raw, err := io.ReadAll(res.Body)
		res.Body.Close()
		if err != nil || string(raw) != want {
			t.Fatalf("got %q, %v", raw, err)
		}
	}
	if res, err := h.fetchRadio(t.Context(), server.URL, false); err == nil {
		res.Body.Close()
		t.Fatal("fetched another resource after exhausting the budget")
	}
}
