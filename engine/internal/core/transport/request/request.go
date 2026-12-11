package core_transport_request

import (
	"context"
	"errors"
	"sync/atomic"
	"time"
)

type Request struct {
	id        ID
	createdAt time.Time

	ctx    context.Context
	cancel context.CancelFunc

	state atomic.Uint32
}

// NewRequest creates a new Request.
func NewRequest(
	ctx context.Context,
	id ID,
	timeout time.Duration,
) *Request {
	var (
		next   context.Context
		cancel context.CancelFunc
	)

	if timeout > 0 {
		next, cancel = context.WithTimeout(
			ctx,
			timeout,
		)
	} else {
		next, cancel = context.WithCancel(ctx)
	}

	return &Request{
		id:        id,
		createdAt: time.Now(),
		ctx:       next,
		cancel:    cancel,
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

func (r *Request) Context() context.Context {
	return r.ctx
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

func (r *Request) CompareAndTransition(
	from, to State,
) bool {
	if !from.CanTransitionTo(to) {
		return false
	}

	return r.state.CompareAndSwap(
		uint32(from),
		uint32(to),
	)
}

func (r *Request) Cancel() {
	r.cancel()
}

func (r *Request) CancellationState() (State, bool) {
	switch err := r.ctx.Err(); {
	case errors.Is(err, context.DeadlineExceeded):
		return StateTimedOut, true

	case errors.Is(err, context.Canceled):
		return StateCancelled, true

	default:
		return r.State(), false
	}
}
