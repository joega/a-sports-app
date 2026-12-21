// Package relay serves one short-lived audio stream to one chosen LAN player.
package relay

import (
	"context"
	"crypto/rand"
	"io"
	"net"
	"net/http"
	"net/netip"
	"sync"
	"time"
)

// Device is a network output. Only its opaque ID and display name go to Qt.
type Device struct {
	ID, Name    string
	Address     netip.AddrPort
	AirPlayInfo string `json:"-"` // Bounded RAOP capabilities, private to the sender.
}

// Stream writes the player's rendered audio as a paced stream.
type Stream func(context.Context, io.Writer) error

type Format int

const (
	OggOpus Format = iota
	MP3
)

type Relay struct {
	URL                     string
	server                  *http.Server
	cancel                  context.CancelFunc
	Ready, Ended            chan struct{}
	mu                      sync.Mutex
	probed, started, closed bool
}

// Keep the LAN port predictable so a firewall can allow a single receiver
// on a single TCP port. Each session still has a fresh unguessable path.
const Port = 24783

func Serve(local, peer netip.Addr, stream Stream, format Format) (*Relay, error) {
	extension, mime := ".ogg", "audio/ogg"
	if format == MP3 {
		extension, mime = ".mp3", "audio/mpeg"
	}
	port := Port
	if local.IsLoopback() {
		port = 0 // Isolate concurrent simulated receivers.
	}
	listener, err := net.ListenTCP("tcp4", &net.TCPAddr{IP: local.AsSlice(), Port: port})
	if err != nil {
		return nil, err
	}
	path := "/" + rand.Text() + extension
	r := &Relay{URL: "http://" + listener.Addr().String() + path, Ready: make(chan struct{}), Ended: make(chan struct{})}
	ctx, cancel := context.WithCancel(context.Background())
	r.cancel = cancel
	r.server = &http.Server{BaseContext: func(net.Listener) context.Context { return ctx }, ReadHeaderTimeout: 3 * time.Second, IdleTimeout: 5 * time.Second, MaxHeaderBytes: 8192}
	r.server.Handler = http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		remote, err := netip.ParseAddrPort(req.RemoteAddr)
		if err != nil || remote.Addr().Unmap() != peer || req.URL.Path != path || req.URL.RawQuery != "" {
			http.NotFound(w, req)
			return
		}
		h := w.Header()
		h.Set("Access-Control-Allow-Origin", "*")
		h.Set("Access-Control-Allow-Headers", "Range, Content-Type")
		h.Set("Access-Control-Allow-Methods", "GET, HEAD, OPTIONS")
		h.Set("Access-Control-Allow-Private-Network", "true")
		h.Set("Content-Type", mime)
		if format == MP3 {
			// Serve a continuous radio stream. Some players interpret
			// chunk lengths in an HTTP/1.1 response as MPEG frame data.
			h.Set("Connection", "close")
			h.Set("Transfer-Encoding", "identity")
		}
		h.Set("Cache-Control", "no-store")
		h.Set("Accept-Ranges", "none")
		switch req.Method {
		case "HEAD", "OPTIONS":
			w.WriteHeader(http.StatusOK)
			return
		case "GET":
		default:
			w.WriteHeader(http.StatusMethodNotAllowed)
			return
		}
		r.mu.Lock()
		if r.started || r.closed {
			r.mu.Unlock()
			w.WriteHeader(http.StatusConflict)
			return
		}
		// Sonos first sniffs the MP3 data with a short GET, then opens
		// the radio stream with Icy-MetaData. A probe must neither advance
		// the playback cursor nor signal the end of the listening session.
		probe := format == MP3 && !r.probed && req.Header.Get("Icy-MetaData") == ""
		if probe {
			r.probed = true
			r.mu.Unlock()
			if !probeRadio(w, req, r.Ready) {
				return
			}
			r.mu.Lock()
			if r.started || r.closed {
				r.mu.Unlock()
				return
			}
		}
		r.started = true
		r.mu.Unlock()
		defer close(r.Ended)
		if !probe {
			w.WriteHeader(http.StatusOK)
			w.(http.Flusher).Flush()
		}
		close(r.Ready)
		_ = stream(req.Context(), w)
	})
	go func() { _ = r.server.Serve(listener) }()
	return r, nil
}

// Four silent MPEG-1 Layer III frames (128 kb/s, 48 kHz stereo) let a
// receiver recognize the format. If it keeps this connection instead of
// making a second request, continue streaming on the original connection.
func probeRadio(w http.ResponseWriter, req *http.Request, ready <-chan struct{}) bool {
	frame := [384]byte{0xff, 0xfb, 0x94, 0x00}
	for range 4 {
		if _, err := w.Write(frame[:]); err != nil {
			return false
		}
	}
	w.(http.Flusher).Flush()
	select {
	case <-req.Context().Done():
		return false
	case <-ready:
		return false
	case <-time.After(300 * time.Millisecond):
		return true
	}
}

// Join the render loop before another output can touch the same timeline.
func (r *Relay) Close() {
	r.mu.Lock()
	r.closed = true
	started := r.started
	r.mu.Unlock()
	r.cancel()
	_ = r.server.Close()
	if started {
		<-r.Ended
	}
}
