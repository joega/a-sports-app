//go:build !linux

package recording

import "testing"

func TestServiceUnsupported(t *testing.T) {
	dir := t.TempDir()
	if Serve(t.Context(), nil, dir) != ErrServiceUnsupported || StopIdle(dir) != ErrServiceUnsupported || Remote(dir).Snapshot().Error != ErrServiceUnsupported.Error() {
		t.Fatal("missing peer transport should fail closed")
	}
}
