package airplay

import (
	"context"
	"net/netip"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"

	"github.com/joega/a-sports-app/audio/internal/relay"
)

const testID = "airplay-0123456789abcdef0123456789abcdef"

func TestStorageUnavailable(t *testing.T) {
	t.Setenv("SPORTS_AIRPLAY_PYTHON", filepath.Join(t.TempDir(), "missing"))
	d := relay.Device{ID: testID}
	c := new(Client)
	if c.Remember(t.Context(), d) != nil || c.HasCredentials(d) {
		t.Fatal("an open receiver should not require storage")
	}
	if err := c.Restore(t.Context(), d); err != ErrStorage || Problem(err) != ErrStorage.Error() {
		t.Fatalf("unexpected restore error %v", err)
	}
	c.remember(d, "private")
	if c.Remember(t.Context(), d) != ErrStorage || !c.HasCredentials(d) {
		t.Fatal("failed save lost session")
	}
	if c.Forget(t.Context(), d.ID) != ErrStorage || c.HasCredentials(d) {
		t.Fatal("failed deletion retained session")
	}
}

// Replace backend selection entirely before launching Python. Check the actual
// JSON/stdio protocol, including the service and account passed to the vault.
func TestStorageBridge(t *testing.T) {
	python, err := exec.LookPath("python3")
	if err != nil {
		t.Skip("requires python3")
	}
	python, err = filepath.Abs(python)
	if err != nil {
		t.Fatal(err)
	}
	t.Setenv("SPORTS_AIRPLAY_PYTHON", python)
	original := storageScript
	t.Cleanup(func() { storageScript = original })
	_, body, ok := strings.Cut(original, "def perform(")
	if !ok || strings.Contains(body, "import keyring") || strings.Contains(body, "from keyring") {
		t.Fatal("could not isolate native backend")
	}
	storageScript = `
import json, sys, os
class native_backend:
    def check(self, service, receiver):
        assert service == "A Sports App"
        assert receiver == "airplay-0123456789abcdef0123456789abcdef"
        assert "private" not in sys.argv
    def get_password(self, service, receiver):
        self.check(service, receiver)
        if os.getenv("FAKE_MISSING"):
            return None
        return "private"
    def set_password(self, service, receiver, secret):
        self.check(service, receiver)
        assert secret == "private"
    def delete_password(self, service, receiver):
        self.check(service, receiver)
        assert not os.getenv("FAKE_MISSING")
def perform(` + body
	ctx := t.Context()
	d := relay.Device{ID: testID, Address: netip.MustParseAddrPort("192.168.1.1:7000")}
	moved := d
	moved.Address = netip.MustParseAddrPort("192.168.1.2:7000")
	other := relay.Device{ID: "airplay-1123456789abcdef0123456789abcdef"}
	c := new(Client)
	c.remember(d, "private")
	c.remember(other, "other")
	if err := c.Remember(ctx, d); err != nil {
		t.Fatal(err)
	}
	if c.HasCredentials(moved) {
		t.Fatal("session leaked to new address")
	}
	if err := c.Restore(ctx, moved); err != nil || c.sessions[key(moved)] != "private" {
		t.Fatalf("missing saved pairing: %v", err)
	}
	c.remember(moved, "")
	if err := c.Restore(ctx, moved); err != nil || c.HasCredentials(moved) {
		t.Fatal("restored a rejected credential")
	}
	if err := c.Forget(ctx, d.ID); err != nil || len(c.sessions) != 1 || !c.HasCredentials(other) {
		t.Fatalf("wrong sessions after forget: %v", err)
	}
	t.Setenv("FAKE_MISSING", "1")
	if c.Restore(ctx, d) != nil || len(c.sessions) != 1 || c.Forget(ctx, d.ID) != nil {
		t.Fatal("missing credential should be harmless")
	}
	if c.Restore(ctx, other) != nil || c.Remember(ctx, other) != ErrStorage {
		t.Fatal("unexpected backend failure handling")
	}
	canceled, cancel := context.WithCancel(ctx)
	cancel()
	if c.Restore(canceled, d) != ErrStorage {
		t.Fatal("expected cancellation")
	}
}
