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

	ErrInvalidCall = errors.New(
		"invalid rpc call",
	)
	ErrBufferTooSmall = errors.New(
		"buffer too small",
	)

	ErrInvalidResponse = errors.New(
		"invalid call response",
	)
)

func StatusFromError(
	err error,
) StatusCode {
	switch {
	case err == nil:
		return StatusOk

	case errors.Is(err, ErrInvalidCall),
		errors.Is(err, ErrInvalidMethod):
		return StatusInvalidRequest

	case errors.Is(err, ErrMethodNotFound):
		return StatusInvalidArguments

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

