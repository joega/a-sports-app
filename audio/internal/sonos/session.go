package sonos

import (
	"context"
	"net"
	"net/http"
	"net/netip"
	"strings"
	"time"

	"github.com/joega/a-sports-app/audio/internal/relay"
)

const (
	transportPath    = "/MediaRenderer/AVTransport/Control"
	transportService = "urn:schemas-upnp-org:service:AVTransport:1"
	instance         = "<InstanceID>0</InstanceID>"
)

type transport struct {
	client *http.Client
	addr   netip.AddrPort
	uri    string
}

func (t transport) call(ctx context.Context, action, args string, result any) error {
	return soap(ctx, t.client, t.addr, transportPath, transportService, action, instance+args, result)
}

func (t transport) owns(ctx context.Context) bool {
	var media struct{ CurrentURI string }
	return t.call(ctx, "GetMediaInfo", "", &media) == nil && media.CurrentURI == t.uri
}

func (t transport) state(ctx context.Context) string {
	var info struct{ CurrentTransportState, CurrentTransportStatus string }
	if t.call(ctx, "GetTransportInfo", "", &info) != nil || info.CurrentTransportStatus != "OK" || !t.owns(ctx) {
		return ""
	}
	return info.CurrentTransportState
}

// AVTransport has no conditional Stop. Recheck the unique relay URI just
// before sending it, including when the stream ends before the next poll.
func (t transport) stop() {
	ctx, cancel := context.WithTimeout(context.Background(), time.Second)
	defer cancel()
	if t.owns(ctx) {
		_ = t.call(ctx, "Stop", "", nil)
	}
}

// A user can regroup speakers or change networks after opening the picker.
// Re-read the group at the selected address before changing its source.
func stillSelected(ctx context.Context, room Room) bool {
	client := newClient(2 * time.Second)
	defer client.CloseIdleConnections()
	current, ok := (player{address: room.Address}).lookup(ctx, client)
	return ok && current.ID == room.ID
}

// Start waits for both the speaker's GET and confirmed playback. The caller
// must join the session with the returned function even after a remote stop.
func Start(ctx context.Context, room Room, stream relay.Stream, stopped func()) (func(), error) {
	addr := room.Address
	if !addr.Addr().Is4() || !addr.Addr().IsPrivate() || addr.Port() != 1400 || !stillSelected(ctx, room) {
		return nil, ErrUnavailable
	}
	return start(ctx, addr, stream, stopped)
}

func start(parent context.Context, addr netip.AddrPort, stream relay.Stream, stopped func()) (func(), error) {
	launch, cancelLaunch := context.WithTimeout(parent, 15*time.Second)
	defer cancelLaunch()
	// Ask the kernel which local interface reaches this speaker, without
	// sending a probe or exposing the relay on other interfaces.
	conn, err := (&net.Dialer{}).DialContext(launch, "udp4", addr.String())
	if err != nil {
		return nil, ErrUnavailable
	}
	local := conn.LocalAddr().(*net.UDPAddr).AddrPort().Addr().Unmap()
	conn.Close()
	r, err := relay.Serve(local, addr.Addr(), stream, relay.MP3)
	if err != nil {
		return nil, ErrUnavailable
	}
	t := transport{newClient(2 * time.Second), addr, "x-rincon-mp3radio:" + strings.TrimPrefix(r.URL, "http:")}
	// The relay URL contains only a numeric address, port and random filename.
	args := "<CurrentURI>" + t.uri + "</CurrentURI><CurrentURIMetaData></CurrentURIMetaData>"
	if t.call(launch, "SetAVTransportURI", args, nil) != nil || !t.owns(launch) {
		r.Close()
		t.client.CloseIdleConnections()
		return nil, ErrUnavailable
	}
	if t.call(launch, "Play", "<Speed>1</Speed>", nil) != nil || !t.waitPlaying(launch, r) {
		t.stop()
		r.Close()
		t.client.CloseIdleConnections()
		select {
		case <-r.Ready:
			return nil, ErrUnavailable
		default:
			return nil, ErrNoStream
		}
	}

	ctx, cancel := context.WithCancel(parent)
	done := make(chan struct{})
	go func() {
		defer close(done)
		defer cancel()
		defer stopped()
		defer t.client.CloseIdleConnections()
		defer r.Close()
		poll := time.NewTicker(2 * time.Second)
		defer poll.Stop()
		for {
			select {
			case <-ctx.Done():
				t.stop()
				return
			case <-r.Ended:
				t.stop()
				return
			case <-poll.C:
				switch t.state(ctx) {
				case "PLAYING", "TRANSITIONING":
				default:
					if ctx.Err() != nil {
						t.stop()
					}
					return
				}
			}
		}
	}()
	return func() { cancel(); <-done }, nil
}

func (t transport) waitPlaying(ctx context.Context, r *relay.Relay) bool {
	select {
	case <-ctx.Done():
		return false
	case <-r.Ended:
		return false
	case <-r.Ready:
	}
	for {
		switch t.state(ctx) {
		case "PLAYING":
			select {
			case <-r.Ended:
				return false
			default:
				return ctx.Err() == nil
			}
		case "TRANSITIONING", "STOPPED":
		default:
			return false
		}
		select {
		case <-ctx.Done():
			return false
		case <-r.Ended:
			return false
		case <-time.After(250 * time.Millisecond):
		}
	}
}
