package airplay

import (
	"encoding/json"
	"net/netip"
	"os"
	"regexp"
	"strings"
	"testing"

	"github.com/joega/a-sports-app/audio/internal/mdns"
)

func TestRAOPReceivers(t *testing.T) {
	first := mdns.Service{
		Instance:         "001122aabbcc@ café @ home ._raop._tcp.local.",
		OriginalInstance: "001122AABBCC@ Café @ Home ._RAOP._TCP.local.",
		Address:          netip.MustParseAddrPort("192.168.1.44:5000"),
	}
	moved := mdns.Service{Instance: "001122aabbcc@Room._raop._tcp.local.", Address: netip.MustParseAddrPort("192.168.1.45:7000")}
	second := mdns.Service{Instance: "021122aabbcc@Bedroom._raop._tcp.local.", Address: netip.MustParseAddrPort("10.0.0.12:5001")}
	got := receivers([]mdns.Service{first, moved, first, second})
	if len(got) != 2 || got[0].Name != "Bedroom" || got[1].Name != "Café @ Home" || got[1].Address != first.Address {
		t.Fatal(got)
	}
	if !regexp.MustCompile("^airplay-[0-9a-f]{32}$").MatchString(got[1].ID) || got[0].ID == got[1].ID {
		t.Fatal(got)
	}
	if d, ok := receiver(moved); !ok || d.ID != got[1].ID {
		t.Fatal("rename or address change affected identity", d)
	}
}

func TestRejectInvalidRAOPServices(t *testing.T) {
	for _, label := range []string{
		"Room", "001122aabbcc", "001122aabbcc@", "001122aabbcc@  ", "001122aabbcc@R\nX",
		"001122aabbcc@Room.extra", "001122aabbcc@\xff", "001122aabbcc@" + strings.Repeat("x", 51),
		"001122aabbcx@X", "001122aabb@X", "000000000000@X", "FFFFFFFFFFFF@X",
	} {
		s := mdns.Service{Instance: label + "." + service, Address: netip.MustParseAddrPort("10.0.0.5:5000")}
		if _, ok := receiver(s); ok {
			t.Errorf("accepted label %q", label)
		}
	}
	s := mdns.Service{Instance: "001122aabbcc@Room._airplay._tcp.local.", Address: netip.MustParseAddrPort("10.0.0.5:5000")}
	if _, ok := receiver(s); ok {
		t.Error("accepted non-RAOP service")
	}
	s.Instance = "001122aabbcc@Room." + service
	for _, addr := range []string{"127.0.0.1:5000", "192.0.2.1:5000", "[fd00::1]:5000", "10.0.0.5:80", "10.0.0.5:0"} {
		s.Address = netip.MustParseAddrPort(addr)
		if _, ok := receiver(s); ok {
			t.Errorf("accepted address %s", addr)
		}
	}
}

func TestRAOPInfo(t *testing.T) {
	pk := strings.Repeat("a", 128)
	s := mdns.Service{
		Instance: "001122aabbcc@Room." + service,
		Address:  netip.MustParseAddrPort("10.0.0.5:5000"),
		TXT: map[string]string{
			"pk": pk, "pw": "true", "cn": "0,1", "sf": "0x4", "am": "Living \"Room\"",
			"vs": strings.Repeat("é", 65), "tp": "\xff", "unknown": "ignored",
		},
	}
	d, ok := receiver(s)
	if !ok || d.AirPlayInfo != `{"am":"Living \"Room\"","cn":"0,1","pk":"`+pk+`","pw":"true","sf":"0x4"}` {
		t.Fatal(d)
	}
	if data, err := json.Marshal(d); err != nil || strings.Contains(string(data), pk) {
		t.Fatal("receiver serialization exposed private metadata or failed", err)
	}
	if airPlayInfo(nil) != "{}" {
		t.Fatal("missing TXT should produce an empty object")
	}
}

func TestDiscoverAirPlayLAN(t *testing.T) {
	if os.Getenv("SPORTS_CHECK_AIRPLAY") != "1" {
		t.Skip("set SPORTS_CHECK_AIRPLAY=1 for one Bonjour browse")
	}
	devices, err := Discover()
	if err != nil {
		t.Fatal(err)
	}
	t.Logf("%d AirPlay audio receiver(s) advertised, no connections opened", len(devices))
}
