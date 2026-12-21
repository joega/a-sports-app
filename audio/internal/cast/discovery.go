// Package cast sends the app's audio to a user-selected Google Cast receiver.
package cast

import (
	"crypto/sha256"
	"encoding/hex"
	"slices"
	"strings"

	"github.com/joega/a-sports-app/audio/internal/mdns"
	"github.com/joega/a-sports-app/audio/internal/relay"
)

const service = "_googlecast._tcp.local."

type Receiver = relay.Device

func receivers(services []mdns.Service) []Receiver {
	found := map[string]Receiver{}
	for _, r := range services {
		name := strings.TrimSpace(r.TXT["fn"])
		raw := strings.ToLower(strings.ReplaceAll(r.TXT["id"], "-", ""))
		if name == "" || len(raw) != 32 {
			continue
		}
		if _, err := hex.DecodeString(raw); err != nil {
			continue
		}
		sum := sha256.Sum256([]byte(raw))
		id := "cast-" + hex.EncodeToString(sum[:16])
		found[id] = Receiver{ID: id, Name: name, Address: r.Address}
	}
	var result []Receiver
	for _, r := range found {
		result = append(result, r)
	}
	slices.SortFunc(result, func(a, b Receiver) int { return strings.Compare(a.Name, b.Name) })
	return result
}

// Discover is one bounded user-initiated browse, with no background polling.
func Discover() ([]Receiver, error) {
	services, err := mdns.Browse(service)
	return receivers(services), err
}
