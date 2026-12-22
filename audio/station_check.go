package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"net"
	"net/http"
	"time"
	"unicode/utf8"
)

type stationCheckResult struct {
	StationID string `json:"stationId"`
	Status    string `json:"status"`
}

// The cursor reads each resource to completion before reading the next.
// Carry the remaining byte allowance across playlists, reloads and segments.
type stationCheckBudget struct {
	body     io.LimitedReader
	requests int
}

func (b *stationCheckBudget) allowRequest() bool {
	b.requests++
	return b.requests <= 16 && b.body.N > 0
}

func stationCheckInput(in io.Reader) (id, addr string) {
	raw, err := bounded(in, 8192)
	if err != nil || !utf8.Valid(raw) || !json.Valid(raw) {
		return "", ""
	}
	// Require exact field names, unique keys and string values.
	d := json.NewDecoder(bytes.NewReader(raw))
	if start, _ := d.Token(); start != json.Delim('{') {
		return "", ""
	}
	fields := make(map[string]string, 2)
	for d.More() {
		key, _ := d.Token()
		value, _ := d.Token()
		name, _ := key.(string)
		s, ok := value.(string)
		_, duplicate := fields[name]
		if !ok || duplicate || (name != "stationId" && name != "streamUrl") {
			return "", ""
		}
		fields[name] = s
	}
	id = fields["stationId"]
	if stations[id] == "" && !customID.MatchString(id) {
		return "", ""
	}
	addr, err = stationURL(id, fields["streamUrl"])
	if err != nil {
		return id, ""
	}
	return id, addr
}

func checkStation(in io.Reader, timeout time.Duration) stationCheckResult {
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	// The one-shot process must also exit on stalled stdin or a decoder
	// that has stopped reading from its context-bound HTTP request.
	type input struct{ id, addr string }
	parsed := make(chan input, 1)
	go func() {
		id, addr := stationCheckInput(in)
		parsed <- input{id, addr}
	}()
	var req input
	select {
	case req = <-parsed:
		if req.addr == "" {
			return stationCheckResult{req.id, "invalid"}
		}
	case <-ctx.Done():
		return stationCheckResult{"", "timeout"}
	}
	done := make(chan string, 1)
	go func() { done <- checkStream(ctx, req.addr) }()
	select {
	case status := <-done:
		return stationCheckResult{req.id, status}
	case <-ctx.Done():
		return stationCheckResult{req.id, "timeout"}
	}
}

func checkStream(ctx context.Context, addr string) string {
	h := playlistCursor{check: &stationCheckBudget{body: io.LimitedReader{N: 12 << 20}}}
	decoded := errors.New("decoded audio")
	err := h.receive(ctx, addr, func(samples []int16, rate int) error {
		if len(samples) >= 2 && rate >= 8000 && rate <= 192000 {
			return decoded
		}
		return errors.New("invalid samples")
	})
	var status *streamHTTPError
	var network net.Error
	switch {
	case ctx.Err() != nil || errors.Is(err, context.DeadlineExceeded):
		return "timeout"
	case errors.Is(err, decoded):
		return "ok"
	case errors.As(err, &status):
		switch status.code {
		case http.StatusUnauthorized, http.StatusForbidden, http.StatusUnavailableForLegalReasons:
			return "restricted"
		}
		return "unavailable"
	case errors.As(err, &network):
		if network.Timeout() {
			return "timeout"
		}
		return "unavailable"
	default:
		return "unsupported"
	}
}
