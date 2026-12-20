package recording

import (
	"context"
	"crypto/sha256"
	"errors"
	"fmt"
	"net"
	"os"
	"path/filepath"
	"time"

	"golang.org/x/sys/unix"
)

func recorderSocket(dataDir string, create bool) (string, error) {
	base := os.Getenv("XDG_RUNTIME_DIR")
	if base == "" {
		base = dataDir
	}
	if !filepath.IsAbs(base) {
		return "", errors.New("runtime directory must be absolute")
	}
	if err := ownedDirectory(base, 0077); err != nil {
		return "", err
	}
	dir := filepath.Join(base, "sports-dvr")
	if create {
		if err := os.Mkdir(dir, 0700); err != nil && !os.IsExist(err) {
			return "", err
		}
	}
	if err := ownedDirectory(dir, 0077); err != nil {
		return "", err
	}
	identity := sha256.Sum256([]byte(filepath.Clean(dataDir)))
	path := filepath.Join(dir, fmt.Sprintf("%x.sock", identity[:8]))
	if len(path) >= 104 {
		return "", errors.New("background recorder socket path is too long")
	}
	return path, nil
}

func checkPeer(conn *net.UnixConn) error {
	raw, err := conn.SyscallConn()
	if err != nil {
		return err
	}
	var peer *unix.Ucred
	var peerErr error
	if err = raw.Control(func(fd uintptr) {
		peer, peerErr = unix.GetsockoptUcred(int(fd), unix.SOL_SOCKET, unix.SO_PEERCRED)
	}); err != nil {
		return err
	}
	if peerErr != nil {
		return peerErr
	}
	if peer.Uid != uint32(os.Getuid()) {
		return errors.New("unexpected background recorder peer")
	}
	return nil
}

// Authenticate before sending any request, including file names and URLs.
func (c remoteStore) connect() (net.Conn, error) {
	path, err := recorderSocket(c.dir, false)
	if err != nil {
		return nil, ErrServiceUnavailable
	}
	conn, err := net.DialTimeout("unix", path, 250*time.Millisecond)
	if err != nil {
		return nil, ErrServiceUnavailable
	}

	_ = conn.SetDeadline(time.Now().Add(serviceTimeout))
	if err := checkPeer(conn.(*net.UnixConn)); err != nil {
		_ = conn.Close()
		return nil, ErrServiceUnavailable
	}

	return conn, nil
}

// Serve runs until cancellation or a successful idle handoff. The caller
// retains responsibility for closing the manager on errors or cancellation.
func Serve(ctx context.Context, manager *Manager, dir string) error {
	if dir != manager.config.DataDir {
		return errors.New("recorder library mismatch")
	}
	path, err := recorderSocket(dir, true)
	if err != nil {
		return err
	}
	// With the index lock held no second service can own this socket.
	if info, statErr := os.Lstat(path); statErr == nil {
		if info.Mode()&os.ModeSocket == 0 {
			return errors.New("background recorder socket path is occupied")
		}
		if err := os.Remove(path); err != nil {
			return err
		}
	} else if !os.IsNotExist(statErr) {
		return statErr
	}
	listener, err := net.ListenUnix("unix", &net.UnixAddr{Name: path, Net: "unix"})
	if err != nil {
		return err
	}
	defer listener.Close()
	if err := os.Chmod(path, 0600); err != nil {
		return err
	}
	cancelWatch := context.AfterFunc(ctx, func() { _ = listener.Close() })
	defer cancelWatch()
	for ctx.Err() == nil {
		conn, err := listener.AcceptUnix()
		if err != nil {
			if ctx.Err() != nil {
				break
			}
			return err
		}
		_ = conn.SetDeadline(time.Now().Add(serviceTimeout))
		if checkPeer(conn) != nil {
			_ = conn.Close()
			continue
		}
		if serveRequest(conn, manager, func() { _ = listener.Close() }) {
			return nil
		}
	}
	return nil
}
