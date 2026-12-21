// Package sonos sends app audio to existing Sonos rooms and groups.
package sonos

import (
	"bufio"
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/xml"
	"errors"
	"net"
	"net/http"
	"net/netip"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/joega/a-sports-app/audio/internal/mdns"
	"github.com/joega/a-sports-app/audio/internal/relay"
	"golang.org/x/net/ipv4"
)

type Room = relay.Device

const zonePlayer = "urn:schemas-upnp-org:device:ZonePlayer:1"
const search = "M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\n" +
	"MAN: \"ssdp:discover\"\r\nMX: 1\r\nST: " + zonePlayer + "\r\n\r\n"

type player struct {
	address netip.AddrPort
	uuid    string
}

func description(addr netip.AddrPort) string {
	return "http://" + addr.String() + "/xml/device_description.xml"
}

// Only contact the sender, never a host or port chosen by a LOCATION header.
func responder(local netip.Prefix, ip netip.Addr, data []byte) (player, bool) {
	if !ip.Is4() || !ip.IsPrivate() || !local.Contains(ip) || ip == local.Addr() {
		return player{}, false
	}
	resp, err := http.ReadResponse(bufio.NewReader(bytes.NewReader(data)), nil)
	if err != nil {
		return player{}, false
	}
	defer resp.Body.Close()
	addr := netip.AddrPortFrom(ip, 1400)
	h := resp.Header
	if resp.StatusCode != http.StatusOK || h.Get("St") != zonePlayer ||
		h.Get("Location") != description(addr) || !strings.Contains(h.Get("Server"), "Sonos/") {
		return player{}, false
	}
	usn, ok := strings.CutSuffix(h.Get("Usn"), "::"+zonePlayer)
	uuid, valid := strings.CutPrefix(usn, "uuid:")
	return player{addr, uuid}, ok && valid && validUUID(uuid)
}

func validUUID(uuid string) bool {
	id, ok := strings.CutPrefix(uuid, "RINCON_")
	return ok && len(id) >= 12 && len(id) <= 32 && strings.Trim(id, "0123456789ABCDEFabcdef") == ""
}

// The mDNS service advertises the secure control API. Use it only as
// evidence for the same fixed local UPnP endpoint used by SSDP.
func advertised(r mdns.Service) (player, bool) {
	uuid := r.TXT["uuid"]
	addr := netip.AddrPortFrom(r.Address.Addr(), 1400)
	return player{addr, uuid}, r.Address.Port() == 1443 && validUUID(uuid) &&
		strings.Contains(r.Instance, strings.ToLower(uuid)) && r.TXT["location"] == description(addr)
}

func browse(iface *net.Interface, local netip.Prefix, results chan<- player) error {
	conn, err := net.ListenUDP("udp4", net.UDPAddrFromAddrPort(netip.AddrPortFrom(local.Addr(), 0)))
	if err != nil {
		return err
	}
	defer conn.Close()
	p := ipv4.NewPacketConn(conn)
	if err := p.SetMulticastInterface(iface); err != nil {
		return err
	}
	if err := p.SetMulticastTTL(1); err != nil {
		return err
	}
	dst := &net.UDPAddr{IP: net.IPv4(239, 255, 255, 250), Port: 1900}
	if err := conn.SetDeadline(time.Now().Add(1600 * time.Millisecond)); err != nil {
		return err
	}
	if _, err := conn.WriteToUDP([]byte(search), dst); err != nil {
		return err
	}
	retry := time.AfterFunc(500*time.Millisecond, func() { _, _ = conn.WriteToUDP([]byte(search), dst) })
	defer retry.Stop()
	var data [8192]byte
	seen := make(map[netip.Addr]bool)
	for n := 0; n < 256 && len(seen) < 32; n++ {
		size, src, err := conn.ReadFromUDPAddrPort(data[:])
		if err != nil {
			break
		}
		ip := src.Addr().Unmap()
		if seen[ip] || size == len(data) {
			continue
		}
		if r, ok := responder(local, ip, data[:size]); ok {
			seen[ip] = true
			results <- r
		}
	}
	return nil
}

type zoneGroup struct {
	Coordinator string `xml:"Coordinator,attr"`
	Members     []struct {
		UUID      string `xml:"UUID,attr"`
		Location  string `xml:"Location,attr"`
		Name      string `xml:"ZoneName,attr"`
		Invisible string `xml:"Invisible,attr"`
	} `xml:"ZoneGroupMember"`
}

// Each player reports the entire household. Trust only its own coordinator
// entry. Nested satellites and hidden stereo partners aren't separate rooms.
func (p player) room(state string) (Room, bool) {
	var topology struct {
		Groups []zoneGroup `xml:"ZoneGroups>ZoneGroup"`
		Legacy []zoneGroup `xml:"ZoneGroup"`
	}
	if xml.Unmarshal([]byte(state), &topology) != nil {
		return Room{}, false
	}
	for _, g := range append(topology.Groups, topology.Legacy...) {
		if !validUUID(g.Coordinator) || (p.uuid != "" && g.Coordinator != p.uuid) {
			continue
		}
		var coordinator string
		var others, members []string
		for _, m := range g.Members {
			if m.Invisible != "" && m.Invisible != "0" {
				continue
			}
			name := strings.Join(strings.Fields(m.Name), " ")
			if name == "" {
				continue
			}
			members = append(members, m.UUID+"\x00"+name)
			if m.UUID == g.Coordinator {
				if m.Location == description(p.address) {
					coordinator = name
				}
			} else if m.UUID != "" {
				others = append(others, name)
			}
		}
		if coordinator != "" {
			slices.Sort(others)
			// Invalidate a cached selection if a different room would hear it.
			slices.Sort(members)
			sum := sha256.Sum256([]byte(g.Coordinator + "\x00" + strings.Join(members, "\x00")))
			name := strings.Join(append([]string{coordinator}, others...), " + ")
			return Room{ID: "sonos-" + hex.EncodeToString(sum[:16]), Name: name, Address: p.address}, true
		}
	}
	return Room{}, false
}

func (p player) lookup(ctx context.Context, client *http.Client) (Room, bool) {
	var result struct{ ZoneGroupState string }
	err := soap(ctx, client, p.address, "/ZoneGroupTopology/Control", "urn:schemas-upnp-org:service:ZoneGroupTopology:1", "GetZoneGroupState", "", &result)
	if err != nil {
		return Room{}, false
	}
	return p.room(result.ZoneGroupState)
}

// Discover performs one bounded scan on demand. No subscriptions or changes
// to group membership are needed to choose an existing playback destination.
func Discover() ([]Room, error) {
	interfaces, err := net.Interfaces()
	if err != nil {
		return nil, err
	}
	players := make(chan player)
	var wg sync.WaitGroup
	var available atomic.Bool
	wg.Add(1)
	go func() {
		defer wg.Done()
		services, err := mdns.Browse("_sonos._tcp.local.")
		if err != nil {
			return
		}
		available.Store(true)
		for _, r := range services {
			if p, ok := advertised(r); ok {
				players <- p
			}
		}
	}()
	for _, iface := range interfaces {
		if iface.Flags&net.FlagUp == 0 || iface.Flags&net.FlagMulticast == 0 || iface.Flags&net.FlagLoopback != 0 {
			continue
		}
		addrs, _ := iface.Addrs()
		for _, addr := range addrs {
			local, err := netip.ParsePrefix(addr.String())
			if err != nil || !local.Addr().Is4() || !local.Addr().IsPrivate() {
				continue
			}
			wg.Add(1)
			go func() {
				defer wg.Done()
				if browse(&iface, local, players) == nil {
					available.Store(true)
				}
			}()
			break
		}
	}
	go func() { wg.Wait(); close(players) }()
	client := newClient(time.Second)
	defer client.CloseIdleConnections()
	found := make(chan Room, 32)
	seen := make(map[netip.AddrPort]bool)
	for p := range players {
		if seen[p.address] || len(seen) >= cap(found) {
			continue
		}
		seen[p.address] = true
		go func() {
			room, _ := p.lookup(context.Background(), client)
			found <- room
		}()
	}
	if !available.Load() {
		return nil, errors.New("no available multicast interface")
	}
	var rooms []Room
	ids := map[string]bool{}
	for range seen {
		r := <-found
		if r.ID != "" && !ids[r.ID] {
			rooms = append(rooms, r)
			ids[r.ID] = true
		}
	}
	slices.SortFunc(rooms, func(a, b Room) int { return strings.Compare(a.Name, b.Name) })
	return rooms, nil
}
