package core_transport_unix

import (
	"sync"

	core_protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
	admission "github.com/eternalpaininside/GoVim/engine/internal/core/transport/admission"
)

type outboundMessage struct {
	message *core_protocol.Message
	pool    *messagePool
	release func()
	done    chan error
}

type outboundQueue struct {
	messages chan outboundMessage
	limiter  admission.AdmissionController

	mtx    sync.Mutex
	closed bool
}

func newOutboundQueue(
	capacity int,
) *outboundQueue {
	return &outboundQueue{
		messages: make(
			chan outboundMessage,
			capacity,
		),
		limiter: admission.NewController(
			int64(capacity),
		),
	}
}

func (q *outboundQueue) tryReserve() bool {
	q.mtx.Lock()
	defer q.mtx.Unlock()

	if q.closed {
		return false
	}

	return q.limiter.TryAcquire()
}

func (q *outboundQueue) release() {
	q.limiter.Release()
}

// enqueueReserved transfers message and reservation
// ownership to the queue on success.
// On failure, the caller retains both.
func (q *outboundQueue) enqueueReserved(
	message outboundMessage,
) bool {
	q.mtx.Lock()
	defer q.mtx.Unlock()

	if q.closed {
		return false
	}

	select {
	case q.messages <- message:
		return true
	default:
		return false
	}
}

func (q *outboundQueue) tryEnqueue(
	message outboundMessage,
) bool {
	if !q.tryReserve() {
		return false
	}

	if !q.enqueueReserved(message) {
		q.release()
		return false
	}

	return true
}

func (q *outboundQueue) close() {
	q.mtx.Lock()
	defer q.mtx.Unlock()

	if q.closed {
		return
	}

	q.closed = true
	close(q.messages)
}

func (q *outboundQueue) complete(
	message outboundMessage,
	err error,
) {
	if message.release != nil {
		message.release()
	} else if message.pool != nil {
		message.pool.Release(message.message)
	}

	q.release()

	if message.done != nil {
		message.done <- err
	}
}

func (q *outboundQueue) drain() {
	for message := range q.messages {
		q.complete(
			message,
			ErrConnectionClosed,
		)
	}
}
