package recording

import (
	"os"
	"path/filepath"
	"testing"
)

func TestLoginOwnershipRequiresIntactMarker(t *testing.T) {
	dir := t.TempDir()
	if enabled, err := LoginEnabled(dir); err != nil || enabled {
		t.Fatalf("new library: enabled=%t, err=%v", enabled, err)
	}
	for _, marker := range []string{"", "0\n", "1\nextra", "1\n"} {
		if err := os.WriteFile(filepath.Join(dir, loginFlag), []byte(marker), 0600); err != nil {
			t.Fatal(err)
		}
		enabled, err := LoginEnabled(dir)
		if enabled != (marker == "1\n") || (err == nil) != enabled {
			t.Fatalf("marker %q: enabled=%t, err=%v", marker, enabled, err)
		}
	}
}
