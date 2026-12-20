package benchmarks

import (
	"errors"
	"net"
	"os"
	"path/filepath"
)

func newListener(
	network string,
) (net.Listener, func() error, error) {
	switch network {
	case "tcp":
		listener, err := net.Listen(
			"tcp",
			"127.0.0.1:0",
		)

		return listener, func() error {
			return nil
		}, err

	case "unix":
		dir, err := os.MkdirTemp(
			"/tmp",
			"gv-bench-",
		)
		if err != nil {
			return nil, nil, err
		}

		listener, err := net.Listen(
			"unix",
			filepath.Join(dir, "s.sock"),
		)
		if err != nil {
			_ = os.RemoveAll(dir)
			return nil, nil, err
		}

		return listener, func() error {
			return os.RemoveAll(dir)
		}, nil

	default:
		return nil, nil, errors.New(
			"unsupported network",
		)
	}
}
