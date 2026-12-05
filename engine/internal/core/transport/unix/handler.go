package core_transport_unix

import (
	"context"

	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
)

type Handler interface {
	Handle(
		ctx context.Context,
		conn *Connection,
		message *protocol.Message,
	) error
}
