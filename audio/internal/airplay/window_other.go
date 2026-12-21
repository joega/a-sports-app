//go:build !windows

package airplay

import "os/exec"

func hideWindow(*exec.Cmd) {}
