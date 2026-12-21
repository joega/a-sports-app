package cast

import (
	"context"
	"crypto/rand"
	"crypto/tls"
	"encoding/json"
	"errors"
	"net"
	"time"

	"github.com/joega/a-sports-app/audio/internal/relay"
)

var ErrUnavailable = errors.New("Cast receiver unavailable")

type payload map[string]any

// Start waits for both a media session and the receiver's HTTP request.
// The caller owns the returned stop function even after a remote disconnect.
func Start(parent context.Context, device Receiver, stream relay.Stream, stopped func()) (func(), error) {
	ctx, cancel := context.WithCancel(parent)
	done := make(chan struct{})
	ready := make(chan struct{})
	go func() {
		defer close(done)
		session(ctx, device, stream, ready)
		select {
		case <-ready:
			stopped()
		default:
		}
	}()
	stop := func() { cancel(); <-done }
	select {
	case <-ready:
		return stop, nil
	case <-done:
		cancel()
		return nil, ErrUnavailable
	case <-ctx.Done():
		stop()
		return nil, ErrUnavailable
	}
}

func session(ctx context.Context, d Receiver, stream relay.Stream, ready chan struct{}) {
	// Cast devices use self-signed certificates. This channel encrypts
	// traffic but doesn't authenticate the device. Only use a trusted LAN.
	dial := tls.Dialer{NetDialer: &net.Dialer{Timeout: 5 * time.Second}, Config: &tls.Config{MinVersion: tls.VersionTLS12, InsecureSkipVerify: true}}
	conn, err := dial.DialContext(ctx, "tcp4", d.Address.String())
	if err != nil {
		return
	}
	defer conn.Close()
	local := conn.LocalAddr().(*net.TCPAddr).AddrPort().Addr().Unmap()
	feed, err := relay.Serve(local, d.Address.Addr(), stream, relay.OggOpus)
	if err != nil {
		return
	}
	defer feed.Close()

	src := "sender-" + rand.Text()
	write := func(dst, ns string, data payload) bool { return send(conn, src, dst, ns, data) == nil }
	connect := func(dst string) bool { return write(dst, connection, payload{"type": "CONNECT", "origin": payload{}}) }
	if !connect(root) || !write(root, receiver, payload{"type": "LAUNCH", "requestId": 1, "appId": defaultApp}) {
		return
	}

	inbox := make(chan message)
	finish := make(chan struct{})
	defer close(finish)
	go func() {
		defer close(inbox)
		for {
			m, err := read(conn)
			if err != nil {
				return
			}
			select {
			case inbox <- m:
			case <-finish:
				return
			}
		}
	}()
	launch := time.NewTimer(15 * time.Second)
	defer launch.Stop()
	ping := time.NewTicker(5 * time.Second)
	defer ping.Stop()
	last := time.Now()
	request := feed.Ready
	var transport string
	var mediaID int64
	started, playing := false, false
	for {
		if !started && playing && mediaID != 0 && request == nil {
			close(ready)
			started = true
			launch.Stop()
		}
		select {
		case <-ctx.Done():
			// Only stop our specific media session. Another sender may now
			// own the receiver application or be playing a different item.
			if mediaID != 0 {
				write(transport, media, payload{"type": "STOP", "mediaSessionId": mediaID, "requestId": 3})
			}
			return
		case <-request:
			request = nil
		case <-feed.Ended:
			return
		case <-launch.C:
			return
		case <-ping.C:
			if time.Since(last) > 16*time.Second || !write(root, heartbeat, payload{"type": "PING"}) {
				return
			}
		case m, ok := <-inbox:
			if !ok {
				return
			}
			if m.dest != src && m.dest != "*" {
				continue
			}
			var reply struct {
				Type      string
				RequestID int
				Status    json.RawMessage
			}
			if json.Unmarshal(m.body, &reply) != nil {
				continue
			}
			last = time.Now()
			switch m.namespace {
			case heartbeat:
				if reply.Type == "PING" && !write(m.source, heartbeat, payload{"type": "PONG"}) {
					return
				}
			case connection:
				if reply.Type == "CLOSE" && (m.source == root || m.source == transport) {
					return
				}
			case receiver:
				if m.source != root {
					continue
				}
				if reply.Type == "LAUNCH_ERROR" || reply.Type == "INVALID_REQUEST" {
					return
				}
				if reply.Type != "RECEIVER_STATUS" {
					continue
				}
				var status struct {
					Applications []struct{ AppID, TransportID string }
				}
				if json.Unmarshal(reply.Status, &status) != nil {
					continue
				}
				var app string
				for _, a := range status.Applications {
					if a.AppID == defaultApp {
						app = a.TransportID
						break
					}
				}
				if transport != "" && transport != app {
					return
				}
				if transport != "" || app == "" {
					continue
				}
				transport = app
				info := payload{"contentId": feed.URL, "contentType": "audio/ogg", "streamType": "LIVE",
					"metadata": payload{"metadataType": 3, "title": "A Sports App"}}
				if !connect(app) || !write(app, media, payload{"type": "LOAD", "requestId": 2, "autoplay": true, "media": info}) {
					return
				}
			case media:
				if transport == "" || m.source != transport {
					continue
				}
				switch reply.Type {
				case "LOAD_FAILED", "LOAD_CANCELLED", "INVALID_REQUEST", "INVALID_PLAYER_STATE", "ERROR":
					return
				case "MEDIA_STATUS":
					var states []struct {
						MediaSessionID int64
						PlayerState    string
						Media          struct{ ContentID string }
					}
					if json.Unmarshal(reply.Status, &states) != nil {
						return
					}
					if len(states) == 0 {
						if started {
							return
						}
						continue
					}
					s := states[0]
					if mediaID == 0 {
						if s.Media.ContentID != feed.URL && !(reply.RequestID == 2 && s.Media.ContentID == "") {
							continue
						}
						if s.PlayerState == "IDLE" {
							return
						}
						if s.PlayerState == "PLAYING" || s.PlayerState == "BUFFERING" {
							mediaID = s.MediaSessionID
						}
					} else if s.MediaSessionID != mediaID || s.PlayerState == "IDLE" || (s.Media.ContentID != "" && s.Media.ContentID != feed.URL) {
						return
					}
					playing = s.PlayerState == "PLAYING"
				}
			}
		}
	}
}
