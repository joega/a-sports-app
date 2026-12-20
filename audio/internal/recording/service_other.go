//go:build !linux

package recording

import (
	"context"
	"net"
)

// Never send library data over a transport without peer authentication.
func (remoteStore) connect() (net.Conn, error)      { return nil, ErrServiceUnsupported }
func Serve(context.Context, *Manager, string) error { return ErrServiceUnsupported }
