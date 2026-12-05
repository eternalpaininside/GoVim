package transport

import (
	"context"

	"github.com/eternalpaininside/GoVim/engine/internal/protocol"
)

type Handler interface {
	Handle(
		ctx context.Context,
		conn *Connection,
		message *protocol.Message,
	) error
}
