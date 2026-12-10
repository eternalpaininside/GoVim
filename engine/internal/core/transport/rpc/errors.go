package core_transport_rpc

import "errors"

var (
	ErrMethodNotFound = errors.New(
		"method not found",
	)
	ErrMethodAlreadyRegistered = errors.New(
		"method already registered",
	)
	ErrInvalidMethod = errors.New(
		"invalid method",
	)

	ErrInvalidHandler = errors.New(
		"invalid handler",
	)

	ErrInvalidRequest = errors.New(
		"invalid rpc request",
	)
	ErrBufferTooSmall = errors.New(
		"buffer too small",
	)
)
