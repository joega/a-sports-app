package cast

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

// Stream writes the player's rendered audio as a paced Ogg Opus stream.
type Stream func(context.Context, io.Writer) error

type relay struct {
	url             string
	server          *http.Server
	cancel          context.CancelFunc
	ready, ended    chan struct{}
	mu              sync.Mutex
	started, closed bool
}

func serve(local, peer netip.Addr, stream Stream) (*relay, error) {
	listener, err := net.ListenTCP("tcp4", &net.TCPAddr{IP: local.AsSlice()})
	if err != nil {
		return nil, err
	}
	path := "/" + rand.Text() + ".ogg"
	r := &relay{url: "http://" + listener.Addr().String() + path, ready: make(chan struct{}), ended: make(chan struct{})}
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
		h.Set("Content-Type", "audio/ogg")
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
		r.started = true
		r.mu.Unlock()
		defer close(r.ended)
		w.WriteHeader(http.StatusOK)
		w.(http.Flusher).Flush()
		close(r.ready)
		_ = stream(req.Context(), w)
	})
	go func() { _ = r.server.Serve(listener) }()
	return r, nil
}

// Join the render loop before another output can touch the same timeline.
func (r *relay) close() {
	r.mu.Lock()
	r.closed = true
	started := r.started
	r.mu.Unlock()
	r.cancel()
	_ = r.server.Close()
	if started {
		<-r.ended
	}
}
