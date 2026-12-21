package cast

import (
	"bytes"
	"context"
	"crypto/tls"
	"encoding/json"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"testing"
	"time"
)

func TestFrames(t *testing.T) {
	for _, data := range []string{"", "\xff\xff\xff\xff", "\x00\x00\x00\x01\xff", "\x00\x00\x00\x02\x32\xff"} {
		if _, err := read(strings.NewReader(data)); err == nil {
			t.Fatal("accepted invalid frame")
		}
	}
}

func TestRelayBoundaries(t *testing.T) {
	local := netip.MustParseAddr("127.0.0.1")
	for _, peer := range []netip.Addr{local, netip.MustParseAddr("127.0.0.2")} {
		r, err := serve(local, peer, func(ctx context.Context, w io.Writer) error {
			_, err := w.Write([]byte("test"))
			return err
		})
		if err != nil {
			t.Fatal(err)
		}
		defer r.close()
		check := func(method, url string, code int) {
			t.Helper()
			req, _ := http.NewRequest(method, url, nil)
			resp, err := http.DefaultClient.Do(req)
			if err != nil {
				t.Fatal(err)
			}
			defer resp.Body.Close()
			if resp.StatusCode != code {
				t.Fatal(method, resp.StatusCode)
			}
		}
		check("GET", r.url+"other", 404)
		if peer != local {
			check("GET", r.url, 404)
			continue
		}
		check("POST", r.url, 405)
		check("OPTIONS", r.url, 200)
		check("HEAD", r.url, 200)
		check("GET", r.url, 200)
		check("GET", r.url, 409)
	}
}

func TestReceiver(t *testing.T) {
	for _, mode := range []string{"play", "rejected", "codec failure", "remote stop", "cancel launch", "takeover"} {
		t.Run(mode, func(t *testing.T) {
			template := httptest.NewTLSServer(nil)
			defer template.Close()
			listener, err := tls.Listen("tcp4", "127.0.0.1:0", template.TLS.Clone())
			if err != nil {
				t.Fatal(err)
			}
			defer listener.Close()
			ctx, cancel := context.WithTimeout(t.Context(), 5*time.Second)
			defer cancel()
			d := Receiver{Address: listener.Addr().(*net.TCPAddr).AddrPort()}
			exited := make(chan struct{})
			result := make(chan func(), 1)
			go func() {
				closeDevice, err := Start(ctx, d, func(ctx context.Context, w io.Writer) error {
					_, _ = w.Write([]byte("OggS"))
					w.(http.Flusher).Flush()
					<-ctx.Done()
					return nil
				}, func() { close(exited) })
				if err != nil && closeDevice != nil {
					t.Error("failed open returned device")
				}
				result <- closeDevice
			}()
			c, err := listener.Accept()
			if err != nil {
				t.Fatal(err)
			}
			defer c.Close()
			_ = c.SetDeadline(time.Now().Add(5 * time.Second))
			receive := func(ns, kind string) message {
				t.Helper()
				m, err := read(c)
				var data struct{ Type string }
				if err != nil || m.namespace != ns || json.Unmarshal(m.body, &data) != nil || data.Type != kind {
					t.Fatal(kind, err, data.Type)
				}
				return m
			}
			src := receive(connection, "CONNECT").source
			receive(receiver, "LAUNCH")
			tell := func(from, ns string, body payload) {
				t.Helper()
				if err := send(c, from, src, ns, body); err != nil {
					t.Fatal(err)
				}
			}
			if mode == "cancel launch" {
				cancel()
				if <-result != nil {
					t.Fatal("cancel failed")
				}
				return
			}
			tell(root, heartbeat, payload{"type": "PING"})
			receive(heartbeat, "PONG")
			tell(root, receiver, payload{"type": "RECEIVER_STATUS", "status": payload{"applications": []payload{{"appId": defaultApp, "transportId": "player"}}}})
			if receive(connection, "CONNECT").dest != "player" {
				t.Fatal("wrong application")
			}
			load := receive(media, "LOAD")
			var body struct {
				Media struct{ ContentID, ContentType, StreamType string }
			}
			if json.Unmarshal(load.body, &body) != nil || body.Media.StreamType != "LIVE" || body.Media.ContentType != "audio/ogg" {
				t.Fatal("invalid LOAD")
			}
			if mode == "rejected" {
				tell("player", media, payload{"type": "LOAD_FAILED"})
				if <-result != nil {
					t.Fatal("rejected launch succeeded")
				}
				return
			}
			resp, err := http.Get(body.Media.ContentID)
			if err != nil {
				t.Fatal(err)
			}
			defer resp.Body.Close()
			data := make([]byte, 4)
			if _, err = io.ReadFull(resp.Body, data); err != nil || string(data) != "OggS" {
				t.Fatal(err)
			}
			tell("player", media, payload{"type": "MEDIA_STATUS", "requestId": 2, "status": []payload{{"mediaSessionId": 42, "playerState": "BUFFERING"}}})
			if mode == "codec failure" {
				tell("player", media, payload{"type": "MEDIA_STATUS", "status": []payload{{"mediaSessionId": 42, "playerState": "IDLE", "idleReason": "ERROR"}}})
				if <-result != nil {
					t.Fatal("buffering acknowledged before successful playback")
				}
				return
			}
			tell("player", media, payload{"type": "MEDIA_STATUS", "requestId": 2, "status": []payload{{"mediaSessionId": 42, "playerState": "PLAYING"}}})
			closeDevice := <-result
			if closeDevice == nil {
				t.Fatal("failed to establish media")
			}
			if mode == "play" {
				closeDevice()
				if !bytes.Contains(receive(media, "STOP").body, []byte(`"mediaSessionId":42`)) {
					t.Fatal("stop didn't match media session")
				}
			} else {
				if mode == "takeover" {
					tell("player", media, payload{"type": "MEDIA_STATUS", "status": []payload{{"mediaSessionId": 43, "playerState": "PLAYING"}}})
				} else {
					tell("player", connection, payload{"type": "CLOSE"})
				}
				select {
				case <-exited:
				case <-ctx.Done():
					t.Fatal("lost receiver went unnoticed")
				}
				closeDevice()
				if _, err := read(c); err == nil {
					t.Fatal("sent command after remote stop")
				}
			}
			if resp, err := http.Get(body.Media.ContentID); err == nil {
				resp.Body.Close()
				t.Fatal("stream still reachable")
			}
		})
	}
}
