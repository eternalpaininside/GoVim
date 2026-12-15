package core_transport_request

import (
	"context"
	"fmt"
	"time"

	admission "github.com/eternalpaininside/GoVim/engine/internal/core/transport/admission"
)

type Handler interface {
	Handle(
		ctx context.Context,
		payload []byte,
	) ([]byte, error)
}

type HandleFunc func(
	ctx context.Context,
	payload []byte,
) ([]byte, error)

func (f HandleFunc) Handle(
	ctx context.Context,
	payload []byte,
) ([]byte, error) {
	return f(ctx, payload)
}

type Manager struct {
	config   RequestConfig
	registry *Registry
	limiter  admission.AdmissionController

	metrics Metrics
}

// NewManager creates a new Manager.
func NewManager(
	config RequestConfig,
) (*Manager, error) {
	if err := config.Validate(); err != nil {
		return nil, fmt.Errorf(
			"request config validate: %w",
			err,
		)
	}

	return &Manager{
		config:   config,
		registry: NewRegistry(),
		limiter: admission.NewController(
			config.MaxConcurrentRequests,
		),
	}, nil
}

func (m *Manager) Execute(
	req *Request,
	payload []byte,
	handler Handler,
) ([]byte, error) {
	if req == nil {
		return nil, ErrInvalidRequestState
	}

	registered, ok := m.registry.Get(
		req.ID(),
	)
	if !ok || registered != req {
		return nil, ErrInvalidRequestState
	}

	if !req.CompareAndTransition(
		StateQueued,
		StateRunning,
	) {
		return nil, ErrInvalidRequestState
	}

	return m.execute(
		req,
		payload,
		handler,
	)
}

func (m *Manager) Admit(
	ctx context.Context,
	id ID,
) (*Request, error) {
	m.metrics.OnReceived()

	request := NewRequest(
		ctx,
		id,
		m.config.DefaultTimeout,
	)

	if !m.registry.Register(request) {
		request.TryTransition(StateRejected)

		m.metrics.OnDuplicate()
		m.metrics.OnFinished(
			StateRejected,
			0,
			false,
		)

		request.Cancel()

		return nil, ErrDuplicateRequest
	}

	if err := m.admit(
		request,
	); err != nil {
		m.finish(
			request,
			time.Time{},
		)
		m.registry.Remove(
			request,
		)
		request.Cancel()

		return nil, err
	}

	if !request.TryTransition(
		StateQueued,
	) {
		m.finish(
			request,
			time.Time{},
		)
		m.registry.Remove(request)
		m.limiter.Release()
		request.Cancel()

		return nil, ErrInvalidRequestState
	}

	return request, nil
}

func (m *Manager) Discard(
	req *Request,
) bool {
	if req == nil {
		return false
	}

	if registered, ok := m.registry.Get(
		req.ID(),
	); !ok || registered != req {
		return false
	}

	if !req.CompareAndTransition(
		StateQueued,
		StateCancelled,
	) {
		return false
	}

	m.finish(req, time.Time{})
	m.Release(req)

	return true
}

func (m *Manager) admit(
	req *Request,
) error {
	if err := req.Context().Err(); err != nil {
		state, _ := req.CancellationState()
		req.TryTransition(state)

		return err
	}

	if !m.limiter.TryAcquire() {
		req.TryTransition(StateRejected)
		m.metrics.OnOverloaded()

		return ErrOverloaded
	}

	return nil
}

func (m *Manager) execute(
	req *Request,
	payload []byte,
	handler Handler,
) ([]byte, error) {
	var startedAt time.Time

	defer func() {
		m.finish(req, startedAt)
	}()

	ctx := req.Context()

	if err := ctx.Err(); err != nil {
		state, _ := req.CancellationState()
		req.TryTransition(state)

		return nil, err
	}

	startedAt = time.Now()
	m.metrics.OnStarted()

	response, err := handler.Handle(ctx, payload)

	if ctxErr := ctx.Err(); ctxErr != nil {
		state, _ := req.CancellationState()
		req.TryTransition(state)

		return nil, ctxErr
	}

	if err != nil {
		req.TryTransition(StateFailed)

		return nil, fmt.Errorf(
			"handler failed: %w",
			err,
		)
	}

	req.TryTransition(StateCompleted)

	return response, nil
}

func (m *Manager) finish(
	req *Request,
	startedAt time.Time,
) {
	started := !startedAt.IsZero()

	if !req.IsTerminal() {
		if started {
			req.TryTransition(StateFailed)
		} else {
			req.TryTransition(StateRejected)
		}
	}

	var duration time.Duration

	if started {
		duration = time.Since(startedAt)
	}

	m.metrics.OnFinished(
		req.State(),
		duration,
		started,
	)
}

func (m *Manager) Cancel(id ID) bool {
	return m.registry.Cancel(id)
}

func (m *Manager) CancelConnection(
	connectionID uint64,
) {
	m.registry.CancelConnection(
		connectionID,
	)
}

// Release releases an admitted request and its resources.
// Must be called by the request owner after Execute returns
// and all response processing is complete.
func (m *Manager) Release(
	req *Request,
) {
	if req == nil ||
		!req.IsTerminal() {
		return
	}

	if m.registry.Remove(req) {
		req.Cancel()
		m.limiter.Release()
	}
}

func (m *Manager) Active() int64 {
	return m.limiter.Active()
}

func (m *Manager) Count() int {
	return m.registry.Count()
}

func (m *Manager) Limit() int64 {
	return m.limiter.Limit()
}

func (m *Manager) Available() int64 {
	return m.limiter.Available()
}

func (m *Manager) Metrics() MetricsSnapshot {
	return m.metrics.Snapshot()
}
