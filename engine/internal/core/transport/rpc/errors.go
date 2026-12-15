package core_transport_rpc

import (
	"context"
	"errors"

	core_transport_request "github.com/eternalpaininside/GoVim/engine/internal/core/transport/request"
)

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

	ErrBufferTooSmall = errors.New(
		"buffer too small",
	)

	ErrInvalidResponse = errors.New(
		"invalid call response",
	)

	ErrInvalidEnvelope = errors.New(
		"invalid envelope",
	)
	ErrInvalidIdentifier = errors.New(
		"invalid identifier",
	)
)

func StatusFromError(
	err error,
) StatusCode {
	switch {
	case err == nil:
		return StatusOK

	case errors.Is(err, ErrInvalidEnvelope),
		errors.Is(err, ErrInvalidIdentifier):
		return StatusInvalidRequest
	case errors.Is(err, ErrMethodNotFound):
		return StatusMethodNotFound

	case errors.Is(err, core_transport_request.ErrOverloaded):
		return StatusOverloaded

	case errors.Is(err, core_transport_request.ErrDuplicateRequest):
		return StatusDuplicateRequest

	case errors.Is(err, context.Canceled):
		return StatusCancelled

	case errors.Is(err, context.DeadlineExceeded):
		return StatusTimeout

	default:
		return StatusInternalError
	}
}
