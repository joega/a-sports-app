package appupdate

import (
	"context"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestLaunchAcknowledgment(t *testing.T) {
	for _, tc := range []struct {
		name, action string
		success      bool
	}{
		{"crash", "exit 1", false},
		{"no acknowledgment", "exit 0", false},
		{"partial line", `printf 'ready 1.10.0' >&3`, false},
		{"wrong version", `echo 'ready 1.9.0' >&3`, false},
		{"wrong channel", `echo 'ready 1.10.0'`, false},
		{"oversized line", `printf '%150s\n' 'ready 1.10.0' >&3`, false},
		{"ready", `echo 'ready 1.10.0' >&3`, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			dir := isolateHome(t)
			t.Setenv("SPORTS_APPRUN_RESTART", "stale")
			t.Setenv("SPORTS_UPDATE_ACK", "9")
			app := filepath.Join(dir, "fixture app")
			script := `#!/bin/sh
[ "$#" = 2 ] && [ "$1" = --mode ] && [ "$2" = live ] || exit 2
[ "$SPORTS_UPDATE_ACK" = 3 ] && [ -z "$SPORTS_APPRUN_RESTART" ] || exit 3
` + tc.action + "\n"
			if err := os.WriteFile(app, []byte(script), 0700); err != nil {
				t.Fatal(err)
			}
			ctx, cancel := context.WithTimeout(t.Context(), 3*time.Second)
			defer cancel()
			if err := launch(ctx, app, "1.10.0"); (err == nil) != tc.success {
				t.Fatalf("launch result: %v", err)
			}
		})
	}
}

func TestLaunchCancellation(t *testing.T) {
	app := filepath.Join(isolateHome(t), "silent")
	if err := os.WriteFile(app, []byte("#!/bin/sh\nexec sleep 10\n"), 0700); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(t.Context(), 100*time.Millisecond)
	defer cancel()
	if err := launch(ctx, app, "1.10.0"); err == nil || ctx.Err() == nil {
		t.Fatal("did not wait for cancellation", err)
	}
	if err := launch(t.Context(), app+".missing", "1.10.0"); err == nil {
		t.Fatal("accepted missing executable")
	}
}
