package mdns

import (
	"net/netip"
	"testing"

	"golang.org/x/net/dns/dnsmessage"
)

func TestBrowseRecords(t *testing.T) {
	const service = "_googlecast._tcp.local."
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
		rows.add(service, data)
	}
	rows.add(service, []byte("short"))
	add(instance, &dnsmessage.SRVResource{Port: 8009, Target: dnsmessage.MustNewName("TV.local.")}, 120)
	add(instance, &dnsmessage.TXTResource{TXT: []string{"fn=Den TV", "id=12345678-1234-1234-1234-123456789abc"}}, 120)

	ip := netip.MustParseAddr("192.168.1.44")
	if len(rows.collect(ip)) != 0 {
		t.Fatal("accepted unadvertised service")
	}
	ptr := &dnsmessage.PTRResource{PTR: dnsmessage.MustNewName("TEST." + service)}
	add(dnsmessage.MustNewName(service), ptr, 120)
	devices := rows.collect(ip)
	if len(devices) != 1 || devices[0].TXT["fn"] != "Den TV" || devices[0].Address.String() != "192.168.1.44:8009" {
		t.Fatal(devices)
	}
	if devices[0].Instance != "test."+service || devices[0].OriginalInstance != "TEST."+service {
		t.Fatal(devices)
	}
	add(dnsmessage.MustNewName(service), ptr, 0)
	if len(rows) > 0 {
		t.Fatal("ignored goodbye")
	}
}
