package core_transport_request

import (
	"sync/atomic"
	"time"
)

type Request struct {
	id        ID
	createdAt time.Time

	state atomic.Uint32
}

// NewRequest creates a new Request.
func NewRequest(
	id ID,
) *Request {
	return &Request{
		id:        id,
		createdAt: time.Now(),
	}
}

func (r *Request) ID() ID {
	return r.id
}

func (r *Request) CreatedAt() time.Time {
	return r.createdAt
}

func (r *Request) State() State {
	return State(r.state.Load())
}

func (r *Request) IsTerminal() bool {
	return r.State().IsTerminal()
}

func (r *Request) TryTransition(next State) bool {
	for {
		old := r.State()

		if !old.CanTransitionTo(next) {
			return false
		}

		if r.state.CompareAndSwap(
			uint32(old),
			uint32(next),
		) {
			return true
		}
	}
}
