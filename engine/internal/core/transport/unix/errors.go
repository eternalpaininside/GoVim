package core_transport_unix

import "errors"

var (
	ErrEmptySocketPath = errors.New(
		"transport: empty socket path",
	)
	ErrInvalidSocketPath = errors.New(
		"transport: invalid socket path",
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
	ErrSocketAlreadyExists = errors.New(
		"transport: socket already exists",
	)
	ErrNilHandler = errors.New(
		"transport: nil handler",
	)
	ErrServerClosed = errors.New(
		"transport: server closed",
	)
	ErrServerAlreadyStarted = errors.New(
		"transport: server already started",
	)
	ErrConnectionNotFound = errors.New(
		"transport: connection not found",
	)
	ErrOutboundQueueFull = errors.New(
		"outbound queue is full",
	)
	ErrInvalidOutboundQueueCapacity = errors.New(
		"transport: invalid outbound queue capacity",
	)
)
