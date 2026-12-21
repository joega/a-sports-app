package airplay

import (
	"bufio"
	"context"
	"errors"
	"io"
	"net"
	"net/http"
	"net/netip"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"

	"github.com/joega/a-sports-app/audio/internal/relay"
)

func TestMissingSender(t *testing.T) {
	t.Setenv("SPORTS_AIRPLAY_PYTHON", filepath.Join(t.TempDir(), "no-such-python"))
	if err := new(Client).Prepare(t.Context(), relay.Device{}, nil); err != ErrRuntime {
		t.Fatal(err)
	}
}

// Exercise the actual bridge, including the PIN prompt, against a receiver
// that only accepts starting verification. It cannot pair or play media.
func TestAirPlayPIN(t *testing.T) {
	if os.Getenv("SPORTS_AIRPLAY_PYTHON") == "" {
		t.Skip("requires the optional pyatv sender")
	}
	var prompts atomic.Int32
	// RAOP speaks HTTP without a Host header, which Go's HTTP server rejects.
	s, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	go func() {
		for {
			conn, err := s.Accept()
			if err != nil {
				return
			}
			_ = conn.SetDeadline(time.Now().Add(5 * time.Second))
			reader := bufio.NewReader(conn)
			for {
				req, err := http.ReadRequest(reader)
				if err != nil {
					break
				}
				_, _ = io.Copy(io.Discard, req.Body)
				req.Body.Close()
				if req.Method != "POST" || req.URL.Path != "/pair-pin-start" {
					io.WriteString(conn, "HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\n\r\n")
					break
				}
				prompts.Add(1)
				io.WriteString(conn, "HTTP/1.1 200 OK\r\nContent-Length: 0\r\n\r\n")
			}
			conn.Close()
		}
	}()
	device := relay.Device{ID: "airplay-0123456789abcdef0123456789abcdef", Address: netip.MustParseAddrPort(s.Addr().String())}
	client := &Client{}
	for _, tt := range []struct {
		name, info, answer string
		want               error
		prompt             bool
	}{
		{"open", `{}`, "", nil, false},
		{"cancel", `{"sf":"0x200"}`, "", context.Canceled, true},
		{"decline", `{"sf":"0x200"}`, "0123", ErrPair, true},
		{"restricted", `{"acl":"1"}`, "", ErrRestricted, false},
		{"password", `{"pw":"true"}`, "", ErrRestricted, false},
		{"format", `{"sr":"96000"}`, "", ErrFormat, false},
	} {
		t.Run(tt.name, func(t *testing.T) {
			ctx, cancel := context.WithTimeout(t.Context(), 8*time.Second)
			defer cancel()
			before := prompts.Load()
			prompted := false
			device.AirPlayInfo = tt.info
			err := client.Prepare(ctx, device, func() string { prompted = true; return tt.answer })
			if !errors.Is(err, tt.want) || tt.prompt != prompted || tt.prompt != (prompts.Load() == before+1) || len(client.sessions) != 0 {
				t.Fatalf("prompted=%v err=%v", prompted, err)
			}
		})
	}
}
