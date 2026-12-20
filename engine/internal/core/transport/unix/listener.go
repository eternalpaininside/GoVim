package core_transport_unix

import (
	"errors"
	"fmt"
	"net"
	"os"
	"path/filepath"
	"strings"
)

const (
	socketName = "unix"
)

type Listener struct {
	listener *net.UnixListener
	path     string
}

// NewListener creates a new Listener.
func NewListener(
	path string,
) (*Listener, error) {
	if strings.TrimSpace(path) == "" {
		return nil, ErrEmptySocketPath
	}
	if !filepath.IsAbs(path) {
		return nil, ErrInvalidSocketPath
	}

	if _, err := os.Lstat(path); err == nil {
		return nil, ErrSocketAlreadyExists
	} else if !os.IsNotExist(err) {
		return nil, fmt.Errorf(
			"socket lstat: %w",
			err,
		)
	}

	addr := &net.UnixAddr{
		Name: path,
		Net:  socketName,
	}

	listener, err := net.ListenUnix(
		socketName,
		addr,
	)
	if err != nil {
		return nil, fmt.Errorf(
			"listen unix: %w",
			err,
		)
	}

	listener.SetUnlinkOnClose(true)

	if err = os.Chmod(
		path, 0o600,
	); err != nil {
		return nil, errors.Join(
			fmt.Errorf(
				"change socket mode: %w",
				err,
			),
			listener.Close(),
		)
	}

	return &Listener{
		listener: listener,
		path:     path,
	}, nil
}

func (l *Listener) Accept() (net.Conn, error) {
	return l.listener.AcceptUnix()
}

func (l *Listener) Path() string {
	return l.path
}

func (l *Listener) Close() error {
	return l.listener.Close()
}
