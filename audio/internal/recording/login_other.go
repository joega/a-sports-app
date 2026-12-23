//go:build !linux

package recording

import "context"

func serviceDigest() string                                    { return "" }
func LoginSupported() bool                                     { return false }
func SetLogin(context.Context, string, *Manager, string) error { return ErrServiceUnsupported }
