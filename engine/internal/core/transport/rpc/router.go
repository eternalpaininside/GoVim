package core_transport_rpc

import (
	"context"
	"fmt"
	"sync"
)

type Router struct {
	mtx      sync.RWMutex
	handlers map[MethodID]Handler
}

func NewRouter() *Router {
	return &Router{
		handlers: make(map[MethodID]Handler),
	}
}

func (r *Router) Register(
	method MethodID,
	handler Handler,
) error {
	if !method.Valid() {
		return ErrInvalidMethod
	}
	if handler == nil {
		return ErrInvalidHandler
	}

	r.mtx.Lock()
	defer r.mtx.Unlock()

	if _, ok := r.handlers[method]; ok {
		return fmt.Errorf(
			"%w: %d",
			ErrMethodAlreadyRegistered,
			method,
		)
	}

	r.handlers[method] = handler

	return nil
}

func (r *Router) Resolve(
	method MethodID,
) (Handler, bool) {
	r.mtx.RLock()
	defer r.mtx.RUnlock()

	handler, ok := r.handlers[method]
	return handler, ok
}

func (r *Router) Dispatch(
	ctx context.Context,
	method MethodID,
	payload []byte,
) ([]byte, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}

	handler, ok := r.Resolve(method)
	if !ok {
		return nil, fmt.Errorf(
			"%w: %d",
			ErrMethodNotFound,
			method,
		)
	}

	return handler(ctx, payload)
}

func (r *Router) Handle(
	ctx context.Context,
	data []byte,
) ([]byte, error) {
	call, err := Decode[MethodID](data)
	if err != nil {
		return nil, fmt.Errorf(
			"decode call: %w",
			err,
		)
	}

	return r.Dispatch(
		ctx,
		call.ID,
		call.Payload,
	)
}

func (r *Router) Count() int {
	r.mtx.RLock()
	defer r.mtx.RUnlock()

	return len(r.handlers)
}
