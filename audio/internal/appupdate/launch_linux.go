package appupdate

import (
	"bufio"
	"context"
	"errors"
	"io"
	"os"
	"os/exec"
	"strings"
	"time"
)

// A private pipe connects just this child to the installer. Do not trust a
// reusable path, a process ID or an old instance's activation response.
func launch(ctx context.Context, app, version string) error {
	r, w, err := os.Pipe()
	if err != nil {
		return err
	}
	defer r.Close()
	cmd := exec.Command(app, "--mode", "live")
	cmd.ExtraFiles = []*os.File{w}
	for _, item := range os.Environ() {
		if !strings.HasPrefix(item, "SPORTS_APPRUN_RESTART=") && !strings.HasPrefix(item, "SPORTS_UPDATE_ACK=") {
			cmd.Env = append(cmd.Env, item)
		}
	}
	cmd.Env = append(cmd.Env, "SPORTS_UPDATE_ACK=3")
	err = cmd.Start()
	w.Close()
	if err != nil {
		return err
	}
	ack := make(chan bool, 1)
	go func() {
		line, err := bufio.NewReader(io.LimitReader(r, 128)).ReadString('\n')
		ack <- err == nil && line == "ready "+version+"\n"
	}()
	select {
	case ok := <-ack:
		if ok {
			_ = cmd.Process.Release()
			return nil
		}
	case <-ctx.Done():
	case <-time.After(30 * time.Second):
	}
	_ = cmd.Process.Kill()
	_ = cmd.Wait()
	return errors.New("new application did not acknowledge startup")
}
