package recording

import (
	"crypto/sha256"
	"fmt"
	"strings"
)

// The ordinary occurrence key blocks capture even on older recorders.
// A second ledger key distinguishes a reversible skip from a consumed
// occurrence, including after a restart. Both expire on the same civil date.
// Keep the ID within the existing limit even for imported 96-byte rule IDs.
func skipMarker(key string) string {
	id, day, _ := strings.Cut(key, ":")
	return fmt.Sprintf("skip-%x:%s", sha256.Sum256([]byte(id)), day)
}
