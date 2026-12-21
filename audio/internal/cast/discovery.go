// Package cast sends the app's audio to a user-selected Google Cast receiver.
package cast

import (
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"net"
	"net/netip"
	"slices"
	"strings"
	"sync"
	"time"

	"golang.org/x/net/dns/dnsmessage"
	"golang.org/x/net/ipv4"
)

const service = "_googlecast._tcp.local."

type Receiver struct {
	ID, Name string
	Address  netip.AddrPort
}

type record struct {
	host       string
	port       uint16
	name, id   string
	advertised bool
}

type records map[string]*record

// Keep records scoped to a single respondent. Never follow a hostname or
// connect to an address supplied by another host in an additional record.
func (rows records) add(packet []byte) {
	var msg dnsmessage.Message
	if msg.Unpack(packet) != nil || !msg.Response || msg.RCode != dnsmessage.RCodeSuccess {
		return
	}
	for _, rr := range append(msg.Answers, msg.Additionals...) {
		if rr.Header.Class&0x7fff != dnsmessage.ClassINET {
			continue
		}
		key := strings.ToLower(rr.Header.Name.String())
		ptr, isPTR := rr.Body.(*dnsmessage.PTRResource)
		if isPTR {
			if key != service {
				continue
			}
			key = strings.ToLower(ptr.PTR.String())
		}
		if !strings.HasSuffix(key, "."+service) {
			continue
		}
		if rr.Header.TTL == 0 {
			delete(rows, key)
			continue
		}
		if rows[key] == nil {
			if len(rows) >= 32 {
				continue
			}
			rows[key] = &record{}
		}
		r := rows[key]
		switch data := rr.Body.(type) {
		case *dnsmessage.PTRResource:
			r.advertised = true
		case *dnsmessage.SRVResource:
			r.port = data.Port
			r.host = strings.ToLower(data.Target.String())
		case *dnsmessage.TXTResource:
			for _, item := range data.TXT {
				k, v, _ := strings.Cut(item, "=")
				switch k {
				case "fn":
					r.name = strings.TrimSpace(v)
				case "id":
					r.id = strings.ToLower(strings.ReplaceAll(v, "-", ""))
				}
			}
		}
	}
}

func (rows records) collect(addr netip.Addr, found map[string]Receiver) {
	for _, r := range rows {
		// Individual TVs and speakers use 8009. Group controllers also
		// advertise dynamic ports. Only accept explicit local services.
		if !r.advertised || r.name == "" || !strings.HasSuffix(r.host, ".local.") || r.port < 1024 || len(r.id) != 32 {
			continue
		}
		if _, err := hex.DecodeString(r.id); err != nil {
			continue
		}
		sum := sha256.Sum256([]byte(r.id))
		id := "cast-" + hex.EncodeToString(sum[:16])
		found[id] = Receiver{id, r.name, netip.AddrPortFrom(addr, r.port)}
	}
}

var group = &net.UDPAddr{IP: net.IPv4(224, 0, 0, 251), Port: 5353}

func browse(iface *net.Interface, local netip.Prefix, query []byte, found map[string]Receiver, mu *sync.Mutex) error {
	// Some receivers ignore legacy queries from ephemeral ports. Prefer
	// standard multicast on 5353, sharing the port with the desktop daemon.
	conn, err := net.ListenMulticastUDP("udp4", iface, group)
	if err != nil {
		conn, err = net.ListenUDP("udp4", net.UDPAddrFromAddrPort(netip.AddrPortFrom(local.Addr(), 0)))
	}
	if err != nil {
		return err
	}
	defer conn.Close()
	p := ipv4.NewPacketConn(conn)
	if err = p.SetMulticastInterface(iface); err != nil {
		return err
	}
	_ = p.SetMulticastTTL(255)
	if _, err = conn.WriteToUDP(query, group); err != nil {
		return err
	}

	answers := map[netip.Addr]records{}
	if err = conn.SetReadDeadline(time.Now().Add(1800 * time.Millisecond)); err != nil {
		return err
	}
	again := time.AfterFunc(850*time.Millisecond, func() { _, _ = conn.WriteToUDP(query, group) })
	defer again.Stop()
	var data [9000]byte
	for n := 0; n < 512; n++ {
		size, src, err := conn.ReadFromUDPAddrPort(data[:])
		if err != nil {
			break
		}
		ip := src.Addr().Unmap()
		if src.Port() != 5353 || !local.Contains(ip) || !ip.IsPrivate() || ip == local.Addr() {
			continue
		}
		if answers[ip] == nil && len(answers) < 64 {
			answers[ip] = records{}
		}
		if rows := answers[ip]; rows != nil {
			rows.add(data[:size])
		}
	}
	mu.Lock()
	defer mu.Unlock()
	for ip, rows := range answers {
		rows.collect(ip, found)
	}
	return nil
}

// Discover is one bounded user-initiated browse, with no background polling.
func Discover() ([]Receiver, error) {
	msg := dnsmessage.Message{Questions: []dnsmessage.Question{{Name: dnsmessage.MustNewName(service), Type: dnsmessage.TypePTR, Class: dnsmessage.ClassINET}}}
	query, err := msg.Pack()
	if err != nil {
		return nil, err
	}
	interfaces, err := net.Interfaces()
	if err != nil {
		return nil, err
	}
	var wg sync.WaitGroup
	var mu sync.Mutex
	found := map[string]Receiver{}
	available := false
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
				if browse(&iface, local, query, found, &mu) == nil {
					mu.Lock()
					available = true
					mu.Unlock()
				}
			}()
			break
		}
	}
	wg.Wait()
	if !available {
		return nil, errors.New("no available multicast interface")
	}
	var result []Receiver
	for _, r := range found {
		result = append(result, r)
	}
	slices.SortFunc(result, func(a, b Receiver) int { return strings.Compare(a.Name, b.Name) })
	return result, nil
}
