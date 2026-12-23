//go:build !linux || !amd64

package updateinstall

import (
	"context"
	"errors"
)

func Managed() bool                         { return false }
func Recover(context.Context) (bool, error) { return false, nil }
func Apply(context.Context, string, string, string, func(context.Context, string) error) error {
	return errors.New("updates require a managed Linux x86-64 installation")
}
