package main

import (
	"bufio"
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"

	"github.com/asticode/go-astits"
	"github.com/grafov/m3u8"
)

type idleConn struct{ net.Conn }

func (c idleConn) Read(p []byte) (int, error) {
	if err := c.SetReadDeadline(time.Now().Add(18 * time.Second)); err != nil {
		return 0, err
	}
	return c.Conn.Read(p)
}

// Stream and HLS URLs can contain private paths and signed query parameters.
// Replacing Go's redirect policy also replaces its ten-request limit.
func streamRedirect(req *http.Request, via []*http.Request) error {
	if len(via) >= 10 {
		return errors.New("stopped after 10 redirects")
	}
	req.Header.Del("Referer")
	return nil
}

var client = &http.Client{CheckRedirect: streamRedirect, Transport: &http.Transport{
	Proxy:                 http.ProxyFromEnvironment,
	ResponseHeaderTimeout: 12 * time.Second,
	TLSHandshakeTimeout:   10 * time.Second,
	IdleConnTimeout:       30 * time.Second,
	DialContext: func(ctx context.Context, network, addr string) (net.Conn, error) {
		d := net.Dialer{Timeout: 10 * time.Second}
		c, err := d.DialContext(ctx, network, addr)
		if err != nil {
			return nil, err
		}
		return idleConn{c}, nil
	},
}}

func (h *playlistCursor) fetchRadio(ctx context.Context, addr string, metadata bool) (*http.Response, error) {
	req, err := http.NewRequestWithContext(ctx, "GET", addr, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", "A-Sports-App/1")
	req.Header.Set("Icy-MetaData", "0")
	if metadata {
		req.Header.Set("Icy-MetaData", "1")
	}
	if h.check != nil && !h.check.allowRequest() {
		return nil, errors.New("station check limit reached")
	}
	res, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	if res.StatusCode < 200 || res.StatusCode >= 300 {
		res.Body.Close()
		return nil, &streamHTTPError{res.StatusCode, res.Status}
	}
	if h.check != nil {
		h.check.body.R = res.Body
		res.Body = struct {
			io.Reader
			io.Closer
		}{&h.check.body, res.Body}
	}
	return res, nil
}

type streamHTTPError struct {
	code   int
	status string
}

func (e *streamHTTPError) Error() string { return "HTTP " + e.status }

type icyReader struct {
	r              io.Reader
	interval, left int
	title          func(string)
}

func (i *icyReader) Read(p []byte) (int, error) {
	if i.left == 0 {
		var n [1]byte
		if _, err := io.ReadFull(i.r, n[:]); err != nil {
			return 0, err
		}
		if n[0] != 0 {
			data := make([]byte, int(n[0])*16)
			if _, err := io.ReadFull(i.r, data); err != nil {
				return 0, err
			}
			if i.title != nil {
				if _, rest, ok := strings.Cut(string(data), "StreamTitle='"); ok {
					if title, _, ok := strings.Cut(rest, "';"); ok {
						i.title(strings.Join(strings.Fields(strings.ToValidUTF8(title, "�")), " "))
					}
				}
			}
		}
		i.left = i.interval
	}
	n, err := i.r.Read(p[:min(len(p), i.left)])
	i.left -= n
	return n, err
}

func (h *playlistCursor) receive(ctx context.Context, addr string, sink sampleSink) error {
	res, err := h.fetchRadio(ctx, addr, h.title != nil)
	if err != nil {
		return err
	}
	defer res.Body.Close()
	if h.connected != nil {
		h.connected()
	}
	var body io.Reader = res.Body
	if interval, _ := strconv.Atoi(res.Header.Get("icy-metaint")); interval > 0 {
		body = &icyReader{body, interval, interval, h.title}
	}
	r := bufio.NewReaderSize(body, 32768)
	magic, err := r.Peek(7)
	if err != nil {
		return err
	}
	if string(magic) != "#EXTM3U" {
		return decode(r, sink)
	}
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	rd, wr := io.Pipe()
	done := make(chan struct{})
	go func() { defer close(done); err := h.hls(ctx, res.Request.URL, r, wr, 0); wr.CloseWithError(err) }()
	err = decode(bufio.NewReaderSize(rd, 32768), sink)
	cancel()
	rd.Close()
	<-done
	return err
}

func bounded(r io.Reader, limit int64) ([]byte, error) {
	b, err := io.ReadAll(io.LimitReader(r, limit+1))
	if int64(len(b)) > limit {
		return nil, errors.New("stream resource too large")
	}
	return b, err
}
func (h *playlistCursor) getBytes(ctx context.Context, base *url.URL, ref string, limit int64) (*url.URL, []byte, error) {
	u, err := base.Parse(ref)
	if err != nil {
		return nil, nil, err
	}
	res, err := h.fetchRadio(ctx, u.String(), false)
	if err != nil {
		return nil, nil, err
	}
	defer res.Body.Close()
	b, err := bounded(res.Body, limit)
	return res.Request.URL, b, err
}

func (h *playlistCursor) hls(ctx context.Context, base *url.URL, source io.Reader, out io.Writer, depth int) error {
	if depth > 3 {
		return errors.New("nested HLS masters")
	}
	raw, err := bounded(source, 1<<20)
	if err != nil {
		return err
	}

	lastSegment := time.Now()
	for {
		parsed, _, err := m3u8.DecodeFrom(bytes.NewReader(raw), true)
		if err != nil {
			return err
		}
		switch pl := parsed.(type) {
		case *m3u8.MasterPlaylist:
			if len(pl.Variants) == 0 {
				return errors.New("empty HLS master")
			}
			v := pl.Variants[0]
			ref := v.URI
			for _, alt := range v.Alternatives {
				if alt.Type == "AUDIO" && alt.URI != "" {
					ref = alt.URI
					break
				}
			}
			u, b, err := h.getBytes(ctx, base, ref, 1<<20)
			if err != nil {
				return err
			}
			return h.hls(ctx, u, bytes.NewReader(b), out, depth+1)
		case *m3u8.MediaPlaylist:
			count := int(pl.Count())
			if !h.started || h.next < pl.SeqNo || h.next > pl.SeqNo+uint64(count) {
				h.next = pl.SeqNo + uint64(max(0, count-3))
				h.started = true
			}
			for n := 0; n < count; n++ {
				seq := pl.SeqNo + uint64(n)
				if seq < h.next {
					continue
				}
				s := pl.Segments[n]
				if s.Limit != 0 || s.Map != nil || pl.Map != nil || s.Key != nil && s.Key.Method != "NONE" || pl.Key != nil && pl.Key.Method != "NONE" {
					return errors.New("unsupported HLS encryption, byte range or initialization map")
				}
				_, b, err := h.getBytes(ctx, base, s.URI, 8<<20)
				if err != nil {
					return err
				}
				if err = segment(ctx, b, out); err != nil {
					return err
				}
				h.next = seq + 1
				lastSegment = time.Now()
			}
			if pl.Closed {
				return io.EOF
			}
			if time.Since(lastSegment) > 30*time.Second {
				return errors.New("HLS playlist stopped advancing")
			}
			select {
			case <-ctx.Done():
				return ctx.Err()
			case <-time.After(time.Duration(max(0.5, min(pl.TargetDuration/2, 4)) * float64(time.Second))):
			}
			base, raw, err = h.getBytes(ctx, base, "", 1<<20)
			if err != nil {
				return err
			}
		default:
			return errors.New("unsupported HLS playlist")
		}
	}
}

func segment(ctx context.Context, b []byte, out io.Writer) error {
	r := bufio.NewReader(bytes.NewReader(b))
	if err := skipID3(r); err != nil {
		return err
	}
	prefix, err := r.Peek(1)
	if err != nil {
		return err
	}
	if prefix[0] != 0x47 {
		_, err = io.Copy(out, r)
		return err
	}
	d := astits.NewDemuxer(ctx, r, astits.DemuxerOptPacketSize(188))
	var pid uint16
	wrote := false
	for {
		item, err := d.NextData()
		if errors.Is(err, astits.ErrNoMorePackets) && wrote {
			return nil
		}
		if err != nil {
			return err
		}
		if item.PMT != nil {
			for _, st := range item.PMT.ElementaryStreams {
				if st.StreamType == astits.StreamTypeAACAudio {
					pid = st.ElementaryPID
					break
				}
			}
		}
		if item.PES != nil && pid != 0 && item.PID == pid {
			if _, err := out.Write(item.PES.Data); err != nil {
				return err
			}
			wrote = true
		}
	}
}

// Preserve the position in the HLS window across HTTP reconnects.
type playlistCursor struct {
	check     *stationCheckBudget
	title     func(string)
	connected func()
	next      uint64
	started   bool
}

type receiver func(context.Context, sampleSink) error

const (
	startupAttempts   = 4
	reconnectAttempts = 8
)

var errRetryStream = errors.New("retry stream now")

// A socket can keep delivering metadata or playlist updates without yielding
// audio. Watch decoded frames independently of the HTTP read deadline.
func (p *Player) attempt(ctx context.Context, receive receiver, timeout time.Duration) (err error) {
	attempt, cancel := context.WithCancel(ctx)
	defer cancel()
	done := make(chan error, 1)

	go func() {
		var conv converter
		done <- receive(attempt, func(samples []int16, rate int) error {
			if err := attempt.Err(); err != nil {
				return err
			}
			return conv.push(p.Append, samples, rate)
		})
	}()
	last, _, _ := p.Stats()
	progress := time.Now()
	tick := time.NewTicker(min(time.Second, timeout))
	defer tick.Stop()
	for {
		select {
		case err = <-done:
			return err
		case <-ctx.Done():
			err = ctx.Err()
		case <-p.retry:
			// A page may have arrived between the button press and dequeue.
			p.mu.Lock()
			interrupted := p.interrupted
			if interrupted {
				p.retryAttempt = 1
			}
			p.mu.Unlock()
			if !interrupted {
				continue
			}
			err = errRetryStream
		case <-tick.C:
			end, _, _ := p.Stats()
			if end != last {
				last = end
				progress = time.Now()
				continue
			}
			if time.Since(progress) < timeout {
				continue
			}
			err = errors.New("no decoded audio before timeout")
		}
		// Join the old producer before touching the HLS cursor or history again.
		cancel()
		<-done
		return err
	}
}

// Keep one HLS cursor and one history across reconnects. An exhausted
// established stream parks until Retry or cancellation, leaving rewind usable.
func (p *Player) stream(ctx context.Context, addr string, initial time.Duration) {
	h := playlistCursor{title: func(title string) {
		runes := []rune(title)
		p.mu.Lock()
		p.title = string(runes[:min(len(runes), 256)])
		p.mu.Unlock()
	}, connected: func() { p.mu.Lock(); p.connected = true; p.mu.Unlock() }}
	receive := func(ctx context.Context, sink sampleSink) error { return h.receive(ctx, addr, sink) }
	delay := initial
	failures := 0
	for ctx.Err() == nil {
		before, _, _ := p.Stats()
		err := p.attempt(ctx, receive, 25*time.Second)
		if ctx.Err() != nil {
			return
		}
		if errors.Is(err, errRetryStream) {
			delay, failures = initial, 0
			continue
		}
		p.mu.Lock()
		established := p.end >= startupFrames
		if p.end-before >= 5*Rate || (before < startupFrames && established) {
			delay, failures = initial, 0
		} else {
			failures++
		}
		p.interrupted = true
		p.title = ""
		p.retryLimit = startupAttempts
		if established {
			p.retryLimit = reconnectAttempts
		}
		p.failed = !established && failures >= startupAttempts
		failed := p.failed
		exhausted := failures >= p.retryLimit
		p.retryAttempt = failures + 1
		if exhausted {
			p.retryAttempt = 0
		}
		p.mu.Unlock()
		if failed {
			return
		}
		var wake <-chan time.Time
		if !exhausted {
			wake = time.After(delay)
		}
		select {
		case <-ctx.Done():
			return
		case <-p.retry:
			delay, failures = initial, 0
			p.mu.Lock()
			p.retryAttempt = 1
			p.mu.Unlock()
		case <-wake:
			delay = min(8*initial, delay*2)
		}
	}
}

// Keep device and timeline at one rate when a station changes its source
// format. Carry fractional position across decoder frame boundaries.
type converter struct {
	rate, phase int
	previous    [2]int16
	have        bool
	buf         []int16
}

func (c *converter) push(write func([]int16) error, pcm []int16, rate int) error {
	return c.convert(write, pcm, rate, Rate)
}

func (c *converter) convert(write func([]int16) error, pcm []int16, rate, target int) error {
	if rate < 8000 || rate > 192000 {
		return fmt.Errorf("unsupported sample rate %d", rate)
	}
	if rate != c.rate {
		c.rate = rate
		c.have = false
	}
	if rate == target {
		return write(pcm)
	}
	c.buf = c.buf[:0]
	for i := 0; i < len(pcm); i += 2 {
		if !c.have {
			c.buf = append(c.buf, pcm[i], pcm[i+1])
			c.have = true
			c.phase = rate
		} else {
			for c.phase <= target {
				// Keep the common 48 kHz divisor constant so the compiler
				// can replace both signed divisions with exact multiplies.
				left, right := int64(c.previous[0]), int64(c.previous[1])
				dl := (int64(pcm[i]) - left) * int64(c.phase)
				dr := (int64(pcm[i+1]) - right) * int64(c.phase)
				if target == Rate {
					c.buf = append(c.buf, int16(left+dl/Rate), int16(right+dr/Rate))
				} else {
					c.buf = append(c.buf, int16(left+dl/int64(target)), int16(right+dr/int64(target)))
				}
				c.phase += rate
			}
			c.phase -= target
		}
		c.previous = [2]int16{pcm[i], pcm[i+1]}
	}
	return write(c.buf)
}
