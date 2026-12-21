// Package airplay sends audio to a user-selected RAOP receiver.
package airplay

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"slices"
	"strings"
	"unicode"
	"unicode/utf8"

	"github.com/joega/a-sports-app/audio/internal/mdns"
	"github.com/joega/a-sports-app/audio/internal/relay"
)

const service = "_raop._tcp.local."

// Retain only the protocol and authentication properties needed by the sender.
// Never truncate flags or keys into a different, apparently valid value.
func airPlayInfo(txt map[string]string) string {
	info := map[string]string{}
	for _, key := range []string{
		"am", "sf", "ft", "flags", "features", "pw", "act", "acl", "et",
		"md", "sr", "ss", "ch", "cn", "tp", "vs", "vn", "pk",
	} {
		if value, ok := txt[key]; ok && len(value) <= 128 && utf8.ValidString(value) {
			info[key] = value
		}
	}
	data, _ := json.Marshal(info)
	return string(data)
}

// RAOP uses a single DNS label containing a 48-bit ID followed by @ and
// the display name. Only the opaque ID survives a rename or address change.
func receiver(r mdns.Service) (relay.Device, bool) {
	addr := r.Address
	if !addr.Addr().Is4() || !addr.Addr().IsPrivate() || addr.Port() < 1024 {
		return relay.Device{}, false
	}
	instance := r.OriginalInstance
	if instance == "" {
		instance = r.Instance
	}
	const suffix = "." + service
	n := len(instance) - len(suffix)
	if n <= 13 || n > 63 || !strings.EqualFold(instance[n:], suffix) {
		return relay.Device{}, false
	}
	raw, name, ok := strings.Cut(instance[:n], "@")
	if !ok || len(raw) != 12 || raw == "000000000000" || strings.EqualFold(raw, "ffffffffffff") {
		return relay.Device{}, false
	}
	mac, err := hex.DecodeString(raw)
	if err != nil || !utf8.ValidString(name) || strings.IndexFunc(name, unicode.IsControl) >= 0 {
		return relay.Device{}, false
	}
	name = strings.TrimSpace(name)
	if name == "" || strings.Contains(name, ".") {
		return relay.Device{}, false
	}
	sum := sha256.Sum256(mac)
	return relay.Device{ID: "airplay-" + hex.EncodeToString(sum[:16]), Name: name, Address: addr, AirPlayInfo: airPlayInfo(r.TXT)}, true
}

func receivers(services []mdns.Service) []relay.Device {
	found := map[string]relay.Device{}
	for _, r := range services {
		d, ok := receiver(r)
		if !ok {
			continue
		}
		if prev, exists := found[d.ID]; !exists || d.Address.Compare(prev.Address) < 0 {
			found[d.ID] = d
		}
	}
	var result []relay.Device
	for _, d := range found {
		result = append(result, d)
	}
	slices.SortFunc(result, func(a, b relay.Device) int {
		if a.Name == b.Name {
			return strings.Compare(a.ID, b.ID)
		}
		return strings.Compare(a.Name, b.Name)
	})
	return result
}

// Discover performs one bounded, user-initiated browse without opening a session.
func Discover() ([]relay.Device, error) {
	services, err := mdns.Browse(service)
	return receivers(services), err
}
