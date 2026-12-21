package cast

import (
	"net/netip"
	"os"
	"testing"

	"github.com/joega/a-sports-app/audio/internal/mdns"
)

func TestCastReceivers(t *testing.T) {
	s := mdns.Service{Address: netip.MustParseAddrPort("192.168.1.44:8009"), TXT: map[string]string{"fn": " Den TV ", "id": "12345678-1234-1234-1234-123456789abc"}}
	devices := receivers([]mdns.Service{s, s})
	if len(devices) != 1 || devices[0].Name != "Den TV" || len(devices[0].ID) != 37 || devices[0].Address != s.Address {
		t.Fatal(devices)
	}
	s.TXT["id"] = "bad"
	if len(receivers([]mdns.Service{s})) != 0 {
		t.Fatal("accepted invalid Cast ID")
	}
}

func TestLocalDiscovery(t *testing.T) {
	if os.Getenv("SPORTS_CHECK_CAST") != "1" {
		t.Skip("opt-in local network check")
	}
	devices, err := Discover()
	if err != nil {
		t.Fatal(err)
	}
	t.Logf("Unique Cast receivers found: %d", len(devices))
}
