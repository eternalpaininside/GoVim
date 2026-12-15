package core_protocol

import "errors"

var (
	ErrInvalidMagic = errors.New(
		"protocol: invalid magic",
	)
	ErrUnsupportedVersion = errors.New(
		"protocol: unsupported version",
	)
	ErrInvalidMessageType = errors.New(
		"protocol: invalid message type",
	)
	ErrUnexpectedPayload = errors.New(
		"protocol: unexpected payload",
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

	ErrBufferTooSmall = errors.New(
		"protocol: buffer too small",
	)
	ErrInvalidMessageSize = errors.New(
		"protocol: invalid message size",
	)
	ErrNilMessage = errors.New(
		"protocol: nil message",
	)
)
