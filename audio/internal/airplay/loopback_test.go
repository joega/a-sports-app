package airplay

import (
	"bufio"
	"bytes"
	"context"
	"fmt"
	"io"
	"net"
	"net/textproto"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/joega/a-sports-app/audio/internal/relay"
)

// Exercise the actual Python sender without discovery or a physical receiver.
func TestAirPlayLoopback(t *testing.T) {
	python := os.Getenv("SPORTS_AIRPLAY_PYTHON")
	if python == "" {
		t.Skip("set SPORTS_AIRPLAY_PYTHON to the absolute path of the pyatv environment's python")
	}
	if !filepath.IsAbs(python) {
		t.Fatal("SPORTS_AIRPLAY_PYTHON must be absolute")
	}
	rtsp, err := net.ListenTCP("tcp4", &net.TCPAddr{IP: net.IPv4(127, 0, 0, 1)})
	if err != nil {
		t.Fatal(err)
	}
	defer rtsp.Close()
	listenUDP := func() *net.UDPConn {
		conn, err := net.ListenUDP("udp4", &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1)})
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { conn.Close() })
		return conn
	}
	audio, control := listenUDP(), listenUDP()
	deadline := time.Now().Add(15 * time.Second)
	ctx, cancel := context.WithDeadline(t.Context(), deadline)
	defer cancel()
	result := make(chan error, 1)
	go func() {
		result <- serveRAOP(rtsp, audio.LocalAddr().(*net.UDPAddr).Port, control.LocalAddr().(*net.UDPAddr).Port, deadline)
	}()

	device := relay.Device{
		ID: "airplay-0123456789abcdef0123456789abcdef", Name: "Test",
		Address:     rtsp.Addr().(*net.TCPAddr).AddrPort(),
		AirPlayInfo: `{"et":"0","cn":"0","tp":"UDP","sr":"44100","ss":"16","ch":"2","pw":"false"}`,
	}
	// Distinct left/right samples expose byte swaps and channel mixups.
	pcm := bytes.Repeat([]byte{0x12, 0x34, 0xfe, 0xdc}, 352)
	ended := make(chan struct{})
	stream := func(ctx context.Context, w io.Writer) error {
		defer close(ended)
		tick := time.NewTicker(352 * time.Second / 44100)
		defer tick.Stop()
		for {
			select {
			case <-ctx.Done():
				return ctx.Err()
			case <-tick.C:
				if _, err := w.Write(pcm); err != nil {
					return err
				}
			}
		}
	}
	client := &Client{}
	stop, err := client.Start(ctx, device, stream, func() {})
	if err != nil {
		select {
		case receiverErr := <-result:
			t.Logf("receiver returned %v", receiverErr)
		default:
		}
		t.Fatal(err)
	}
	if err := audio.SetReadDeadline(time.Now().Add(3 * time.Second)); err != nil {
		t.Error(err)
	}
	var packet [2048]byte
	for range 2 {
		n, _, err := audio.ReadFromUDP(packet[:])
		if err != nil {
			t.Error(err)
			break
		}
		if n != 12+len(pcm) || packet[0] != 0x80 || packet[1]&0x7f != 96 || !bytes.Equal(packet[12:n], pcm) {
			t.Errorf("unexpected RTP packet (%d bytes), starts with %x", n, packet[:min(n, 20)])
			break
		}
	}
	stop()
	select {
	case err := <-result:
		if err != nil {
			t.Error(err)
		}
	case <-ctx.Done():
		t.Error("RTSP connection did not close")
	}
	select {
	case <-ended:
	case <-ctx.Done():
		t.Error("PCM producer did not exit")
	}
}

// serveRAOP accepts a single unpaired AirPlay v1 session. Legacy receivers
// can decline /info, so the sender must rely on the advertised capabilities.
func serveRAOP(listener *net.TCPListener, audio, control int, deadline time.Time) error {
	conn, err := listener.Accept()
	if err != nil {
		return err
	}
	defer conn.Close()
	if err := conn.SetDeadline(deadline); err != nil {
		return err
	}
	reader := textproto.NewReader(bufio.NewReader(conn))
	tornDown := false
	for {
		line, err := reader.ReadLine()
		if err == io.EOF && tornDown {
			return nil
		}
		if err != nil {
			return fmt.Errorf("reading RTSP request (TEARDOWN received: %t): %w", tornDown, err)
		}
		headers, err := reader.ReadMIMEHeader()
		if err != nil {
			return err
		}
		var body []byte
		if value := headers.Get("Content-Length"); value != "" {
			size, err := strconv.ParseUint(value, 10, 20)
			if err != nil {
				return err
			}
			body = make([]byte, size)
			if _, err := io.ReadFull(reader.R, body); err != nil {
				return err
			}
		}
		method, _, _ := strings.Cut(line, " ")
		status, extra := "200 OK", ""
		switch method {
		case "GET":
			status = "404 Not Found"
		case "SETUP":
			extra = fmt.Sprintf("Session: 1\r\nTransport: RTP/AVP/UDP;unicast;mode=record;server_port=%d;control_port=%d\r\n", audio, control)
		case "SET_PARAMETER":
			if bytes.Contains(bytes.ToLower(body), []byte("volume:")) {
				return fmt.Errorf("sender changed receiver volume: %q", body)
			}
		case "TEARDOWN":
			tornDown = true
		}
		if _, err := fmt.Fprintf(conn, "RTSP/1.0 %s\r\nCSeq: %s\r\n%sContent-Length: 0\r\n\r\n", status, headers.Get("CSeq"), extra); err != nil {
			return err
		}
	}
}
