package core_transport_unix

import (
	"sync"

	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
)

const maxPooledPayloadSize = 128 * 1024

type messagePool struct {
	pool sync.Pool
}

func (p *messagePool) Acquire() *protocol.Message {
	if value := p.pool.Get(); value != nil {
		return value.(*protocol.Message)
	}

	return &protocol.Message{}
}

func (p *messagePool) Release(
	message *protocol.Message,
) {
	if message == nil {
		return
	}

	message.Header = protocol.Header{}

	if cap(message.Payload) > maxPooledPayloadSize {
		message.Payload = nil
	} else {
		message.Payload = message.Payload[:0]
	}

	p.pool.Put(message)
}
