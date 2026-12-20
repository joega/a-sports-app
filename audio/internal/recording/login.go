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
	raw, err := readMetadataFile(filepath.Join(dir, loginFlag), 2)
	if os.IsNotExist(err) {
		return false, nil
	}
	if err != nil || string(raw) != "1\n" {
		return false, errors.New("Cannot verify login recorder ownership. Check library permissions.")
	}
	return true, nil
}
