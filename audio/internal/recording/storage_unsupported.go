//go:build !windows && !linux && !darwin

package recording

import "errors"

func availableBytes(string) (int64, error) { return 0, errors.ErrUnsupported }
