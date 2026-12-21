package airplay

import (
	"bufio"
	"context"
	_ "embed"
	"encoding/json"
	"errors"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"sync"
	"time"

	"github.com/joega/a-sports-app/audio/internal/relay"
)

//go:embed sender.py
var sender string

var (
	ErrUnavailable = errors.New("AirPlay stopped. Choose an output to resume.")
	ErrRuntime     = errors.New("AirPlay sender missing. Install pyatv 0.18.0 in the app’s airplay environment.")
	ErrPair        = errors.New("AirPlay verification failed. Select the receiver again to pair.")
	ErrRestricted  = errors.New("This AirPlay receiver requires a password or Home access. Choose another output.")
	ErrFormat      = errors.New("AirPlay receiver requires an unsupported audio format.")
	ErrConnect     = errors.New("AirPlay connection failed. Check the receiver and network.")
)

// Session credentials are scoped to the selected ID and network endpoint.
// Only explicit Remember, Restore and Forget operations access OS storage.
type Client struct {
	mu        sync.Mutex
	sessions  map[string]string
	storageMu sync.Mutex
}

func key(d relay.Device) string { return d.ID + "@" + d.Address.String() }

func (c *Client) remember(d relay.Device, secret string) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.rememberLocked(d, secret)
}

func (c *Client) rememberLocked(d relay.Device, secret string) {
	if c.sessions == nil || len(c.sessions) >= 32 {
		c.sessions = make(map[string]string)
	}
	c.sessions[key(d)] = secret
}

func interpreter() string {
	if path := os.Getenv("SPORTS_AIRPLAY_PYTHON"); filepath.IsAbs(path) {
		return path
	}
	exe, err := os.Executable()
	if err != nil {
		return ""
	}
	base := filepath.Join(filepath.Dir(exe), "airplay")
	if runtime.GOOS == "windows" {
		return filepath.Join(base, "Scripts", "python.exe")
	}
	return filepath.Join(base, "bin", "python")
}

type bridge struct {
	cmd    *exec.Cmd
	input  io.WriteCloser
	output *bufio.Reader
}

type message struct {
	Status      string
	Credentials string
}

func (c *Client) launch(ctx context.Context, d relay.Device, mode string) (*bridge, error) {
	c.mu.Lock()
	secret, known := c.sessions[key(d)]
	c.mu.Unlock()
	cmd := exec.CommandContext(ctx, interpreter(), "-I", "-u", "-c", sender)
	hideWindow(cmd)
	input, err := cmd.StdinPipe()
	if err != nil {
		return nil, ErrRuntime
	}
	stdout, err := cmd.StdoutPipe()
	if err != nil {
		input.Close()
		return nil, ErrRuntime
	}
	if cmd.Start() != nil {
		input.Close()
		stdout.Close()
		return nil, ErrRuntime
	}
	b := &bridge{cmd, input, bufio.NewReaderSize(stdout, 8192)}
	err = json.NewEncoder(input).Encode(map[string]any{"address": d.Address.Addr().String(), "port": d.Address.Port(), "id": d.ID, "info": d.AirPlayInfo, "mode": mode, "credentials": secret, "force": known && secret == ""})
	if err != nil {
		b.abort()
		return nil, ErrRuntime
	}
	return b, nil
}

func (b *bridge) abort() {
	b.input.Close()
	_ = b.cmd.Process.Kill()
	_ = b.cmd.Wait()
}

func (b *bridge) read() (message, error) {
	var msg message
	raw, err := b.output.ReadSlice('\n')
	if err != nil || json.Unmarshal(raw, &msg) != nil {
		return msg, ErrConnect
	}
	switch msg.Status {
	case "missing":
		return msg, ErrRuntime
	case "restricted":
		return msg, ErrRestricted
	case "format":
		return msg, ErrFormat
	case "auth":
		return msg, ErrPair
	case "pin", "ready", "paired", "playing":
		return msg, nil
	default:
		return msg, ErrConnect
	}
}

// Prepare performs device verification only after explicit selection. The old
// route keeps playing while the user reads the code from the TV.
func (c *Client) Prepare(ctx context.Context, d relay.Device, prompt func() string) error {
	b, err := c.launch(ctx, d, "prepare")
	if err != nil {
		return err
	}
	defer b.abort()
	m, err := b.read()
	if err != nil {
		return err
	}
	if m.Status == "ready" {
		return nil
	}
	if m.Status != "pin" {
		return ErrConnect
	}
	pin := prompt()
	if pin == "" {
		return context.Canceled
	}
	if len(pin) != 4 {
		return ErrPair
	}
	for _, digit := range pin {
		if digit < '0' || digit > '9' {
			return ErrPair
		}
	}
	if _, err = io.WriteString(b.input, pin+"\n"); err != nil {
		return ErrConnect
	}
	m, err = b.read()
	if err != nil || m.Status != "paired" || m.Credentials == "" {
		return ErrPair
	}
	c.remember(d, m.Credentials)
	return nil
}

func (c *Client) Start(ctx context.Context, d relay.Device, stream relay.Stream, stopped func()) (func(), error) {
	// The supervisor cancels ctx before closing a route. Keep the process alive
	// briefly on shutdown so pyatv can send TEARDOWN to just this session.
	child, kill := context.WithCancel(context.Background())
	b, err := c.launch(child, d, "play")
	if err != nil {
		kill()
		return nil, err
	}
	timer := time.AfterFunc(12*time.Second, kill)
	cancelOpen := context.AfterFunc(ctx, kill)
	m, err := b.read()
	timer.Stop()
	cancelOpen()
	if err != nil || m.Status != "playing" || ctx.Err() != nil {
		kill()
		b.abort()
		if err == ErrPair {
			c.remember(d, "")
		}
		if err == nil {
			err = ErrConnect
		}
		return nil, err
	}
	mix, cancel := context.WithCancel(ctx)
	done := make(chan struct{})
	go func() {
		defer close(done)
		defer kill()
		defer cancel()
		_ = stream(mix, b.input)
		_ = b.input.Close()
		reap := time.AfterFunc(1500*time.Millisecond, kill)
		_ = b.cmd.Wait()
		reap.Stop()
		if mix.Err() == nil {
			stopped()
		}
	}()
	return func() {
		cancel()
		timeout := time.AfterFunc(2*time.Second, kill)
		<-done
		timeout.Stop()
	}, nil
}

// Problem allows only fixed user-facing messages to cross the helper boundary.
func Problem(err error) string {
	switch err {
	case ErrStorage, ErrRuntime, ErrConnect, ErrFormat, ErrRestricted, ErrPair, ErrUnavailable:
		return err.Error()
	}
	return ""
}
