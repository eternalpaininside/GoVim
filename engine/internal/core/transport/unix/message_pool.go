package core_transport_unix

import (
	"sync"

	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
)

const maxPooledPayloadSize = 128 * 1024

// TODO: Evaluate a larger pooled payload size limit
// under realistic workloads with variable message sizes.
//
// TODO: Introduce size-class-based buffer pools
// to reduce allocation pressure and memory waste.
//
// Compare allocation rate, GC frequency, retained memory,
// throughput and tail latency before and after changes.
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
