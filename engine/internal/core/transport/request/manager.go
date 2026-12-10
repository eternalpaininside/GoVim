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
	ctx context.Context,
	id ID,
	payload []byte,
	handler Handler,
) ([]byte, error) {
	m.metrics.OnReceived()

	req := NewRequest(
		ctx,
		id,
		m.config.DefaultTimeout,
	)
	defer req.Cancel()

	if !m.registry.Register(req) {
		req.TryTransition(StateRejected)

		m.metrics.OnDuplicate()
		m.metrics.OnFinished(
			StateRejected,
			0,
			false,
		)

		return nil, ErrDuplicateRequest
	}
	defer m.registry.Remove(req)

	if err := m.admit(req); err != nil {
		m.finish(req, time.Time{})

		return nil, err
	}
	defer m.limiter.Release()

	return m.execute(
		req,
		payload,
		handler,
	)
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

	if !req.TryTransition(StateRunning) {
		return nil, ErrInvalidRequestState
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
