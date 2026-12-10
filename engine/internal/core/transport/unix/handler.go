package core_transport_unix

import (
	"context"
)

type Handler interface {
	Handle(
		ctx context.Context,
		payload []byte,
	) ([]byte, error)
}
