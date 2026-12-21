package relay

import (
	"bytes"
	"context"
	"io"
	"net/http"
	"net/netip"
	"strings"
	"testing"

	"github.com/hajimehoshi/go-mp3"
)

func TestRelayBoundaries(t *testing.T) {
	local := netip.MustParseAddr("127.0.0.1")
	for _, peer := range []netip.Addr{local, netip.MustParseAddr("127.0.0.2")} {
		r, err := Serve(local, peer, func(ctx context.Context, w io.Writer) error {
			_, err := w.Write([]byte("test"))
			return err
		}, OggOpus)
		if err != nil {
			t.Fatal(err)
		}
		defer r.Close()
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
		check("GET", r.URL+"other", 404)
		if peer != local {
			check("GET", r.URL, 404)
			continue
		}
		check("POST", r.URL, 405)
		check("OPTIONS", r.URL, 200)
		check("HEAD", r.URL, 200)
		check("GET", r.URL, 200)
		check("GET", r.URL, 409)
	}
}

func TestRadioResponse(t *testing.T) {
	local := netip.MustParseAddr("127.0.0.1")
	r, err := Serve(local, local, func(_ context.Context, w io.Writer) error {
		_, err := io.WriteString(w, "raw audio")
		return err
	}, MP3)
	if err != nil {
		t.Fatal(err)
	}
	defer r.Close()
	if !strings.HasSuffix(r.URL, ".mp3") {
		t.Fatal("wrong extension")
	}
	resp, err := http.Get(r.URL)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	if resp.Header.Get("Content-Type") != "audio/mpeg" || len(resp.TransferEncoding) != 0 || !resp.Close {
		t.Fatal("unexpected radio framing", resp.Header, resp.TransferEncoding)
	}
	data, err := io.ReadAll(resp.Body)
	if err != nil || len(data) != 4*384+len("raw audio") || string(data[4*384:]) != "raw audio" {
		t.Fatal("radio response", len(data), err)
	}
	decoder, err := mp3.NewDecoder(bytes.NewReader(data[:4*384]))
	if err != nil {
		t.Fatal(err)
	}
	pcm, err := io.ReadAll(decoder)
	if err != nil || decoder.SampleRate() != 48000 || !bytes.Equal(pcm, make([]byte, 4*1152*4)) {
		t.Fatal("invalid silent MP3 probe", err)
	}
	<-r.Ready
	<-r.Ended
}
