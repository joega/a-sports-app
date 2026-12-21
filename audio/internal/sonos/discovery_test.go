package sonos

import (
	"encoding/hex"
	"encoding/xml"
	"fmt"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/joega/a-sports-app/audio/internal/mdns"
)

const testUUID = "RINCON_0123456789AB01400"

func TestZonePlayerAdvertisement(t *testing.T) {
	local := netip.MustParsePrefix("192.168.1.10/24")
	ip := netip.MustParseAddr("192.168.1.23")
	packet := "HTTP/1.1 200 OK\r\nLOCATION: http://192.168.1.23:1400/xml/device_description.xml\r\n" +
		"SERVER: Linux UPnP/1.0 Sonos/26.1-76230 (ZPS3)\r\nST: " + zonePlayer + "\r\nUSN: uuid:" + testUUID + "::" + zonePlayer + "\r\n\r\n"
	p, ok := responder(local, ip, []byte(packet))
	if !ok || p.uuid != testUUID || p.address != netip.AddrPortFrom(ip, 1400) {
		t.Fatal(p)
	}
	for _, other := range []string{"192.168.1.10", "192.168.2.23", "127.0.0.1", "8.8.8.8", "::1"} {
		if _, ok := responder(local, netip.MustParseAddr(other), []byte(strings.Replace(packet, ip.String(), other, 1))); ok {
			t.Error("accepted", other)
		}
	}
	for from, to := range map[string]string{"200": "404", "Sonos/": "Other/", "ZonePlayer": "MediaRenderer", "RINCON_": "fake_", "192.168.1.23": "192.168.1.24", ":1400/": ":9000/", "http://": "http://a@", "device_description.xml": "forward", testUUID: "RINCON_invalid"} {
		if _, ok := responder(local, ip, []byte(strings.Replace(packet, from, to, 1))); ok {
			t.Error("accepted", to)
		}
	}
}

const testGroup = `<ZoneGroup Coordinator="` + testUUID + `">
<ZoneGroupMember UUID="other" ZoneName="Patio"/>
<ZoneGroupMember UUID="` + testUUID + `" Location="http://192.168.1.23:1400/xml/device_description.xml" ZoneName=" Den &amp; Loft ">
<Satellite UUID="sub" ZoneName="Sub"/></ZoneGroupMember>
<ZoneGroupMember UUID="right" ZoneName="Right" Invisible="1"/>
<ZoneGroupMember UUID="third" ZoneName="Kitchen" Invisible="0"/>
</ZoneGroup>`

func TestGroupCoordinator(t *testing.T) {
	p := player{netip.MustParseAddrPort("192.168.1.23:1400"), testUUID}
	state := "<ZoneGroupState><ZoneGroups>" + testGroup + "</ZoneGroups></ZoneGroupState>"
	r, ok := p.room(state)
	if !ok || r.Name != "Den & Loft + Kitchen + Patio" || r.Address != p.address || !strings.HasPrefix(r.ID, "sonos-") || len(r.ID) != 38 {
		t.Fatal(r)
	}
	for _, change := range []string{
		strings.Replace(state, "Patio", "Library", 1),
		strings.Replace(state, "other", "new-member", 1),
		strings.Replace(state, `Invisible="1"`, `Invisible="0"`, 1),
	} {
		if changed, ok := p.room(change); !ok || r.ID == changed.ID {
			t.Error("changed group kept its selection")
		}
	}
	if _, err := hex.DecodeString(r.ID[6:]); err != nil {
		t.Fatal(err)
	}
	if legacy, ok := p.room("<ZoneGroups>" + testGroup + "</ZoneGroups>"); !ok || legacy != r {
		t.Fatal(legacy)
	}
	for _, bad := range []string{"<", strings.Replace(state, testUUID, "other", 1), strings.Replace(state, "192.168.1.23", "192.168.1.24", 1), strings.Replace(state, "Location=", `Invisible="1" Location=`, 1)} {
		if _, ok := p.room(bad); ok {
			t.Error("accepted malformed, hidden or mismatched group")
		}
	}
}

func TestReadOnlyTopology(t *testing.T) {
	const service = "urn:schemas-upnp-org:service:ZoneGroupTopology:1"
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != "POST" || r.URL.RequestURI() != "/ZoneGroupTopology/Control" || r.Header.Get("SOAPAction") != `"`+service+`#GetZoneGroupState"` {
			t.Error("unexpected request", r.Method, r.URL, r.Header.Get("SOAPAction"))
			w.WriteHeader(400)
			return
		}
		fmt.Fprintf(w, `<s:Envelope xmlns:s="%s"><s:Body><u:GetZoneGroupStateResponse xmlns:u="%s"><ZoneGroupState>`, envelopeNS, service)
		state := fmt.Sprintf(`<ZoneGroups><ZoneGroup Coordinator="%s"><ZoneGroupMember UUID="%s" ZoneName="Office" Location="http://%s/xml/device_description.xml"/></ZoneGroup></ZoneGroups>`, testUUID, testUUID, r.Host)
		xml.EscapeText(w, []byte(state))
		fmt.Fprint(w, `</ZoneGroupState></u:GetZoneGroupStateResponse></s:Body></s:Envelope>`)
	}))
	defer server.Close()
	p := player{netip.MustParseAddrPort(server.Listener.Addr().String()), testUUID}
	r, ok := p.lookup(t.Context(), newClient(time.Second))
	if !ok || r.Name != "Office" || !stillSelected(t.Context(), r) {
		t.Fatal(r)
	}
	r.ID = "sonos-stale"
	if stillSelected(t.Context(), r) {
		t.Fatal("accepted stale selection")
	}
}

func TestLocalDiscovery(t *testing.T) {
	if os.Getenv("SPORTS_CHECK_SONOS") != "1" {
		t.Skip("opt-in local network check")
	}
	rooms, err := Discover()
	if err != nil {
		t.Fatal(err)
	}
	for _, r := range rooms {
		if !stillSelected(t.Context(), r) {
			t.Fatal("room changed before playback preflight")
		}
	}
	t.Logf("Unique Sonos rooms or groups found: %d", len(rooms))
}

func TestSonosAdvertisement(t *testing.T) {
	s := mdns.Service{Address: netip.MustParseAddrPort("192.168.1.23:1443"), Instance: strings.ToLower(testUUID) + "._sonos._tcp.local.", TXT: map[string]string{"uuid": testUUID, "location": "http://192.168.1.23:1400/xml/device_description.xml"}}
	p, ok := advertised(s)
	if !ok || p.uuid != testUUID || p.address != netip.MustParseAddrPort("192.168.1.23:1400") {
		t.Fatal(p)
	}
	for _, addr := range []string{"192.168.1.23:8009", "192.168.1.24:1443"} {
		bad := s
		bad.Address = netip.MustParseAddrPort(addr)
		if _, ok := advertised(bad); ok {
			t.Error("accepted", addr)
		}
	}
	s.TXT["uuid"] = "RINCON_1123456789AB01400"
	if _, ok := advertised(s); ok {
		t.Error("accepted mismatched UUID")
	}
}
