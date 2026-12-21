package sonos

import (
	"context"
	"encoding/xml"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

func TestSession(t *testing.T) {
	for _, mode := range []string{"play", "probe then play", "takeover", "remote stop", "lost ownership at stop", "play failed", "no GET", "decoder failed", "connection lost"} {
		t.Run(mode, func(t *testing.T) {
			t.Parallel()
			ctx, cancel := context.WithTimeout(t.Context(), 6*time.Second)
			defer cancel()
			var uri atomic.Value
			var probes, stops atomic.Int32
			var remoteStop atomic.Bool
			client := newClient(5 * time.Second)
			defer client.CloseIdleConnections()
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				var envelope struct {
					Body struct {
						Action struct {
							XMLName                       xml.Name
							InstanceID, CurrentURI, Speed string
						} `xml:",any"`
					}
				}
				if xml.NewDecoder(r.Body).Decode(&envelope) != nil {
					t.Error("invalid SOAP envelope")
					w.WriteHeader(400)
					return
				}
				a := envelope.Body.Action
				action := a.XMLName.Local
				if r.Method != "POST" || r.URL.Path != transportPath || a.XMLName.Space != transportService ||
					r.Header.Get("SOAPAction") != `"`+transportService+"#"+action+`"` || a.InstanceID != "0" {
					t.Error("invalid AVTransport request")
				}
				var fields string
				switch action {
				case "SetAVTransportURI":
					if !strings.HasPrefix(a.CurrentURI, "x-rincon-mp3radio://127.0.0.1:") || !strings.HasSuffix(a.CurrentURI, ".mp3") {
						t.Error("unexpected radio URI")
						w.WriteHeader(400)
						return
					}
					uri.Store(a.CurrentURI)
				case "GetMediaInfo":
					fields = "<CurrentURI>" + uri.Load().(string) + "</CurrentURI>"
				case "Play":
					if a.Speed != "1" {
						t.Error("invalid speed")
					}
					if mode == "play failed" {
						w.WriteHeader(500)
						return
					}
					if mode == "no GET" {
						break
					}
					url := "http:" + strings.TrimPrefix(uri.Load().(string), "x-rincon-mp3radio:")
					if mode == "probe then play" {
						probe, err := client.Get(url)
						if err != nil {
							t.Error(err)
							w.WriteHeader(500)
							return
						}
						var header [4]byte
						_, err = io.ReadFull(probe.Body, header[:])
						probe.Body.Close()
						if err != nil || header[0] != 0xff {
							t.Error("missing probe data")
						}
					}
					get, _ := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
					get.Header.Set("Icy-MetaData", "1")
					resp, err := client.Do(get)
					if err != nil {
						t.Error(err)
						w.WriteHeader(500)
						return
					}
					t.Cleanup(func() { resp.Body.Close() })
					data := make([]byte, 4)
					if _, err := io.ReadFull(resp.Body, data); err != nil || string(data) != "test" || resp.Header.Get("Content-Type") != "audio/mpeg" {
						t.Error("missing MP3 stream")
					}
					if mode == "connection lost" {
						resp.Body.Close()
					}
				case "GetTransportInfo":
					state, status := "PLAYING", "OK"
					if probes.Add(1) == 1 {
						state = "TRANSITIONING"
					}
					if remoteStop.Load() {
						state = "STOPPED"
					}
					if mode == "decoder failed" {
						status = "ERROR_OCCURRED"
					}
					fields = "<CurrentTransportState>" + state + "</CurrentTransportState><CurrentTransportStatus>" + status + "</CurrentTransportStatus>"
				case "Stop":
					stops.Add(1)
				default:
					t.Errorf("unexpected action %q", action)
				}
				fmt.Fprintf(w, `<s:Envelope xmlns:s="%s"><s:Body><u:%sResponse xmlns:u="%s">%s</u:%sResponse></s:Body></s:Envelope>`, envelopeNS, action, transportService, fields, action)
			}))
			defer server.Close()
			if mode == "no GET" {
				var end context.CancelFunc
				ctx, end = context.WithTimeout(ctx, 500*time.Millisecond)
				defer end()
			}
			exited := make(chan struct{})
			stop, err := start(ctx, server.Listener.Addr().(*net.TCPAddr).AddrPort(), func(ctx context.Context, w io.Writer) error {
				_, _ = io.WriteString(w, "test")
				w.(http.Flusher).Flush()
				<-ctx.Done()
				return nil
			}, func() { close(exited) })
			switch mode {
			case "play failed", "no GET", "decoder failed", "connection lost":
				want := ErrUnavailable
				if mode == "no GET" || mode == "play failed" {
					want = ErrNoStream
				}
				if stop != nil || err != want {
					t.Fatal("wrong launch result", err)
				}
				select {
				case <-exited:
					t.Error("callback on failed launch")
				default:
				}
				return
			}
			if err != nil || probes.Load() < 2 {
				t.Fatal("playback not confirmed", err)
			}
			defer stop()
			if mode == "takeover" || mode == "lost ownership at stop" {
				uri.Store("x-rincon-queue:RINCON_OTHER#0")
			}
			if mode == "remote stop" {
				remoteStop.Store(true)
			}
			if mode == "play" || mode == "probe then play" || mode == "lost ownership at stop" {
				stop()
			}
			select {
			case <-ctx.Done():
				t.Fatal("session did not finish")
			case <-exited:
			}
			shouldStop := mode == "play" || mode == "probe then play"
			if (shouldStop && stops.Load() != 1) || (!shouldStop && stops.Load() != 0) {
				t.Fatal("unexpected Stop count", stops.Load())
			}
		})
	}
}

func TestInvalidRoom(t *testing.T) {
	for _, addr := range []string{"127.0.0.1:1400", "203.0.113.1:1400", "192.168.1.1:80", "[::1]:1400"} {
		if _, err := Start(t.Context(), Room{Address: netip.MustParseAddrPort(addr)}, nil, nil); err != ErrUnavailable {
			t.Fatal("accepted invalid room")
		}
	}
}

func TestRejectControlResponses(t *testing.T) {
	client := newClient(time.Second)
	defer client.CloseIdleConnections()
	for _, mode := range []string{"redirect", "fault", "oversized", "wrong response"} {
		t.Run(mode, func(t *testing.T) {
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				if r.URL.Path != transportPath {
					t.Error("followed redirect")
					return
				}
				if mode == "redirect" {
					http.Redirect(w, r, "/other", http.StatusTemporaryRedirect)
					return
				}
				body := `<u:PlayResponse xmlns:u="` + transportService + `"/>`
				switch mode {
				case "fault":
					body = "<s:Fault/>"
				case "oversized":
					body += strings.Repeat(" ", 256<<10)
				case "wrong response":
					body = strings.Replace(body, "PlayResponse", "StopResponse", 1)
				}
				fmt.Fprintf(w, `<s:Envelope xmlns:s="%s"><s:Body>%s</s:Body></s:Envelope>`, envelopeNS, body)
			}))
			defer server.Close()
			tr := transport{client: client, addr: server.Listener.Addr().(*net.TCPAddr).AddrPort()}
			if tr.call(t.Context(), "Play", "<Speed>1</Speed>", nil) != ErrUnavailable {
				t.Error("accepted unsafe response")
			}
		})
	}
}
