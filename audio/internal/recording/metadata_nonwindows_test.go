//go:build !windows

package recording

import "os"

func grantSharedWrite(path string) error {
	return os.Chmod(path, 0666)
}
