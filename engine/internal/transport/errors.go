package transport

import "errors"

var (
	ErrEmptySocketPath = errors.New(
		"transport: empty socket path",
	)
	ErrInvalidConnectionsCount = errors.New(
		"transport: invalid connections count",
	)
	ErrInvalidTimeout = errors.New(
		"transport: invalid timeout",
	)
	ErrConnectionClosed = errors.New(
		"transport: connection closed",
	)
)
