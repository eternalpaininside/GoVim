package core_transport_request

import (
	"context"
	"fmt"
	"time"

	admission "github.com/eternalpaininside/GoVim/engine/internal/core/transport/admission"
)

type Handler func(ctx context.Context) error

type Manager struct {
	config   RequestConfig
	registry *Registry
	limiter  admission.AdmissionController

	metrics RequestsMetrics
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
	handler Handler,
) error {
	m.metrics.OnReceived()

	req := NewRequest(
		ctx,
		id,
		m.config.DefaultTimeout,
	)
	defer req.Cancel()

	var (
		acquired bool
		started   bool
		startedAt time.Time
	)

	defer func() {
		if !req.IsTerminal() {
			if started {
				req.TryTransition(StateFailed)
			}else {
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

		if acquired {
			m.limiter.Release()
		}
	}()

	if !m.registry.Register(req) {
		req.TryTransition(StateRejected)
		m.metrics.OnDuplicate()

		return ErrDuplicateRequest
	}
	defer m.registry.Remove(req)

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

	acquired = true

	if err := req.Context().Err(); err != nil {
		state, _ := req.CancellationState()
		req.TryTransition(state)

		return err
	}

	if !req.TryTransition(StateRunning) {
		return ErrInvalidRequestState
	}

	started = true
	startedAt = time.Now()

	m.metrics.OnStarted()

	err := handler(req.Context())
	switch {
	case req.Context().Err() != nil:
		state, _ := req.CancellationState()
		req.TryTransition(state)

		return req.Context().Err()

	case err != nil:
		req.TryTransition(StateFailed)
		return fmt.Errorf(
			"handler failed: %w",
			err,
		)
	default:
		req.TryTransition(StateCompleted)
	}

	return nil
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
