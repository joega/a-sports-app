package airplay

import (
	"bytes"
	"context"
	_ "embed"
	"encoding/json"
	"errors"
	"os/exec"
	"regexp"
	"strings"
	"time"

	"github.com/joega/a-sports-app/audio/internal/relay"
)

//go:embed storage.py
var storageScript string

var ErrStorage = errors.New("AirPlay could not access secure credential storage.")
var receiverID = regexp.MustCompile(`^airplay-[0-9a-f]{32}$`)

func credential(ctx context.Context, operation, id, secret string) (string, error) {
	if !receiverID.MatchString(id) {
		return "", ErrStorage
	}
	ctx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, interpreter(), "-I", "-c", storageScript)
	hideWindow(cmd)
	request, _ := json.Marshal([3]string{operation, id, secret})
	cmd.Stdin = bytes.NewReader(request)
	data, err := cmd.Output()
	var result string
	if err != nil || json.Unmarshal(data, &result) != nil {
		return "", ErrStorage
	}
	return result, nil
}

func (c *Client) HasCredentials(d relay.Device) bool {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.sessions[key(d)] != ""
}

// Remember persists an existing pairing only after the receiver is opted in.
func (c *Client) Remember(ctx context.Context, d relay.Device) error {
	c.storageMu.Lock()
	defer c.storageMu.Unlock()
	c.mu.Lock()
	secret := c.sessions[key(d)]
	c.mu.Unlock()
	if secret == "" {
		return nil
	}
	_, err := credential(ctx, "save", d.ID, secret)
	return err
}

// Restore is for explicit saved reconnects. Never overwrite a newer pairing
// or the empty marker left by a rejected credential (which forces a PIN).
func (c *Client) Restore(ctx context.Context, d relay.Device) error {
	c.storageMu.Lock()
	defer c.storageMu.Unlock()
	c.mu.Lock()
	_, known := c.sessions[key(d)]
	c.mu.Unlock()
	if known {
		return nil
	}
	secret, err := credential(ctx, "load", d.ID, "")
	if err != nil || secret == "" {
		return err
	}
	c.mu.Lock()
	defer c.mu.Unlock()
	if _, known := c.sessions[key(d)]; !known {
		c.rememberLocked(d, secret)
	}
	return nil
}

// Forget clears every session for this ID even when the vault is unavailable.
func (c *Client) Forget(ctx context.Context, id string) error {
	c.storageMu.Lock()
	defer c.storageMu.Unlock()
	c.ClearSessions(id)
	_, err := credential(ctx, "delete", id, "")
	return err
}

// ClearSessions forgets session-only pairings without consulting the vault.
func (c *Client) ClearSessions(id string) {
	c.mu.Lock()
	defer c.mu.Unlock()
	for k := range c.sessions {
		if strings.HasPrefix(k, id+"@") {
			delete(c.sessions, k)
		}
	}
}
