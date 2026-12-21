package cast

import (
	"net/netip"
	"os"
	"testing"

	"golang.org/x/net/dns/dnsmessage"
)

func TestBrowseRecords(t *testing.T) {
	rows := records{}
	instance := dnsmessage.MustNewName("Test." + service)
	msg := dnsmessage.Message{Header: dnsmessage.Header{Response: true}}
	add := func(name dnsmessage.Name, body dnsmessage.ResourceBody, ttl uint32) {
		t.Helper()
		msg.Answers = []dnsmessage.Resource{{Header: dnsmessage.ResourceHeader{Name: name, Class: 0x8001, TTL: ttl}, Body: body}}
		data, err := msg.Pack()
		if err != nil {
			t.Fatal(err)
		}
		rows.add(data)
	}
	rows.add([]byte("short"))
	add(instance, &dnsmessage.SRVResource{Port: 8009, Target: dnsmessage.MustNewName("TV.local.")}, 120)
	add(instance, &dnsmessage.TXTResource{TXT: []string{"fn=Den TV", "id=12345678-1234-1234-1234-123456789abc"}}, 120)
	devices := map[string]Receiver{}
	ip := netip.MustParseAddr("192.168.1.44")
	rows.collect(ip, devices)
	if len(devices) != 0 {
		t.Fatal("accepted unadvertised service")
	}
	ptr := &dnsmessage.PTRResource{PTR: instance}
	add(dnsmessage.MustNewName(service), ptr, 120)
	rows.collect(ip, devices)
	rows.collect(ip, devices)
	if len(devices) != 1 {
		t.Fatal(devices)
	}
	for id, d := range devices {
		if d.Name != "Den TV" || len(id) != 37 || d.Address.String() != "192.168.1.44:8009" {
			t.Fatal(d)
		}
	}
	add(dnsmessage.MustNewName(service), ptr, 0)
	if len(rows) > 0 {
		t.Fatal("ignored goodbye")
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
