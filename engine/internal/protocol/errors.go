package protocol

import "errors"

var (
	ErrInvalidMagic = errors.New(
		"protocol: invalid magic",
	)
	ErrUnsupporteVersion = errors.New(
		"protocol: unsupported version",
	)
	ErrInvalidMessageType = errors.New(
		"protocol: invalid message type",
	)
	ErrUnsupportedFlags = errors.New(
		"protocol: unsupported flags",
	)
	ErrPayloadTooLarge = errors.New(
		"protocol: payload too large",
	)
	ErrInvalidHeaderSize = errors.New(
		"protocol: invalid header size",
	)
	ErrPayloadSizeMismatch = errors.New(
		"protocol: payload size mismatch",
	)
)
