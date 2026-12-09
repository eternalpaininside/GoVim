package core_transport_unix

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"sync/atomic"

	core_logger "github.com/eternalpaininside/GoVim/engine/internal/core/logger"
	admission "github.com/eternalpaininside/GoVim/engine/internal/core/transport/admission"
	request "github.com/eternalpaininside/GoVim/engine/internal/core/transport/request"
)

type UnixServer struct {
	config  Config
	handler Handler

	listener *Listener

	mtx   sync.RWMutex
	conns map[uint64]*Connection

	nextID atomic.Uint64

	started bool
	closed  bool

	cancel context.CancelFunc

	logger *core_logger.Logger

	wg   sync.WaitGroup
	once sync.Once

	done       chan struct{}
	closeError error

	metrics        Metrics
	controller     admission.AdmissionController
	requestManager RequestManager
}

// NewServer creates a new Server.
func NewServer(
	config Config,
	logger *core_logger.Logger,
	handler Handler,
) (*UnixServer, error) {
	if logger == nil {
		return nil, errors.New("nil logger")
	}

	if err := config.Validate(); err != nil {
		return nil, fmt.Errorf(
			"config validate: %w",
			err,
		)
	}

	if handler == nil {
		return nil, ErrNilHandler
	}

	controller := admission.NewController(
		int64(config.MaxConnections),
	)

	reqsManager, err := request.NewManager(
		config.requestConfig(),
	)
	if err != nil {
		return nil, fmt.Errorf(
			"new request manager: %w",
			err,
		)
	}

	return &UnixServer{
		config:         config,
		handler:        handler,
		conns:          make(map[uint64]*Connection),
		logger:         logger,
		cancel:         nil,
		done:           make(chan struct{}),
		controller:     controller,
		requestManager: reqsManager,
	}, nil
}

func (s *UnixServer) ConnectionsCount() int {
	s.mtx.RLock()
	defer s.mtx.RUnlock()

	return len(s.conns)
}

func (s *UnixServer) IsRunning() bool {
	s.mtx.RLock()
	defer s.mtx.RUnlock()

	return s.started &&
		!s.closed
}

func (s *UnixServer) SocketPath() string {
	return s.config.SocketPath
}

func (s *UnixServer) Metrics() MetricsSnapshot {
	return s.metrics.Snapshot()
}

func (s *UnixServer) RequestsMetrics() request.MetricsSnapshot {
	return s.requestManager.Metrics()
}
