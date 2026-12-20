package recording

import (
	"errors"
	"os"
	"path/filepath"
)

// Like Yakker, the opt-in belongs to the library, not a running UI. Never
// start a second scheduler just because its owner's socket is unavailable.
const loginFlag = "login-recorder.enabled"

func LoginEnabled(dir string) (bool, error) {
	info, err := os.Lstat(filepath.Join(dir, loginFlag))
	if os.IsNotExist(err) {
		return false, nil
	}
	if err != nil || !info.Mode().IsRegular() || info.Size() != 2 {
		return false, errors.New("Cannot verify login recorder ownership. Check library permissions.")
	}
	return true, nil
}
