// Package mdns browses local service advertisements during a speaker scan.
package mdns

import (
	"errors"
	"net"
	"net/netip"
	"strings"
	"sync"
	"time"

	"golang.org/x/net/dns/dnsmessage"
	"golang.org/x/net/ipv4"
)

// Service always uses the packet source, never a host from the DNS records.
type Service struct {
	Address          netip.AddrPort
	Instance         string // Lowercase key for matching.
	OriginalInstance string // PTR spelling for display.
	TXT              map[string]string
}

type record struct {
	host     string
	port     uint16
	txt      map[string]string
	instance string
}

type records map[string]*record

// Keep records scoped to a single respondent. Never follow a hostname or
// connect to an address supplied by another host in an additional record.
func (rows records) add(service string, packet []byte) {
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
			r.instance = data.PTR.String()
		case *dnsmessage.SRVResource:
			r.port = data.Port
			r.host = strings.ToLower(data.Target.String())
		case *dnsmessage.TXTResource:
			r.txt = make(map[string]string)
			for _, item := range data.TXT {
				k, v, ok := strings.Cut(item, "=")
				if ok {
					r.txt[strings.ToLower(k)] = v
				}
			}
		}
	}
}

func (rows records) collect(addr netip.Addr) []Service {
	var services []Service
	for key, r := range rows {
		if r.instance != "" && strings.HasSuffix(r.host, ".local.") && r.port >= 1024 {
			services = append(services, Service{
				Address:  netip.AddrPortFrom(addr, r.port),
				Instance: key, OriginalInstance: r.instance, TXT: r.txt,
			})
		}
	}
	return services
}

var group = &net.UDPAddr{IP: net.IPv4(224, 0, 0, 251), Port: 5353}

func browse(iface *net.Interface, local netip.Prefix, service string, query []byte, found *[]Service, mu *sync.Mutex) error {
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
			rows.add(service, data[:size])
		}
	}
	mu.Lock()
	defer mu.Unlock()
	for ip, rows := range answers {
		*found = append(*found, rows.collect(ip)...)
	}
	return nil
}

// Browse is one bounded user-initiated browse, with no background polling.
func Browse(service string) ([]Service, error) {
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
	var found []Service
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
				if browse(&iface, local, service, query, &found, &mu) == nil {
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
	return found, nil
}
