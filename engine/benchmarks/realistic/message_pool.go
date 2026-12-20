package realistic

import (
	"sync"

	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
)

const maxPooledPayloadSize = 512 * 1024

type messagePool struct {
	pool sync.Pool
}

func (p *messagePool) acquire(size int) *protocol.Message {
	var message *protocol.Message

	if value := p.pool.Get(); value != nil {
		message = value.(*protocol.Message)
	} else {
		message = new(protocol.Message)
	}

	if cap(message.Payload) < size {
		message.Payload = make([]byte, size)
	} else {
		message.Payload = message.Payload[:size]
	}

	return message
}

func (p *messagePool) release(message *protocol.Message) {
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
