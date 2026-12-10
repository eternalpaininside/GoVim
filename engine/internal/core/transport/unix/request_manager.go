package core_transport_unix

import (
	"context"

	request "github.com/eternalpaininside/GoVim/engine/internal/core/transport/request"
)

type RequestManager interface {
	Execute(
		ctx context.Context,
		id request.ID,
		payload []byte,
		handler request.Handler,
	) ([]byte, error)
	Cancel(
		id request.ID,
	) bool
	CancelConnection(
		connectionID uint64,
	)

	Metrics() request.MetricsSnapshot
}
