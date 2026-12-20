package core_transport_unix

import (
	"context"
	"errors"
	"fmt"
	"net"
	"sync"

	core_logger "github.com/eternalpaininside/GoVim/engine/internal/core/logger"
	admission "github.com/eternalpaininside/GoVim/engine/internal/core/transport/admission"
	request "github.com/eternalpaininside/GoVim/engine/internal/core/transport/request"
	"go.uber.org/zap"
)

type Handler interface {
	Handle(
		ctx context.Context,
		payload []byte,
	) ([]byte, error)
}

type RequestManager interface {
	Admit(
		ctx context.Context,
		id request.ID,
	) (*request.Request, error)
	Execute(
		request *request.Request,
		payload []byte,
		handler request.Handler,
	) ([]byte, error)
	Discard(
		req *request.Request,
	) bool
	Release(
		req *request.Request,
	)
	Cancel(
		id request.ID,
	) bool
	CancelConnection(
		connectionID uint64,
	)

	Metrics() request.MetricsSnapshot
}

type ServerState uint8

const (
	ServerCreated ServerState = iota
	ServerRunning
	ServerStopping
	ServerStopped
)

func (s ServerState) CanTransitionTo(
	next ServerState,
) bool {
	switch s {
	case ServerCreated:
		return next == ServerRunning ||
			next == ServerStopped

	case ServerRunning:
		return next == ServerStopping

	case ServerStopping:
		return next == ServerStopped

	case ServerStopped:
		return false

	default:
		return false
	}
}

func (s ServerState) IsTerminal() bool {
	return s == ServerStopped
}

type UnixServer struct {
	// Dependencies
	config         Config
	handler        Handler
	logger         *core_logger.Logger
	requestManager RequestManager
	controller     admission.AdmissionController

	// Connections
	listener *Listener
	conns    map[uint64]*Connection
	nextID   uint64
	pool     messagePool

	// Lifecycle
	mtx        sync.RWMutex
	state      ServerState
	cancel     context.CancelFunc
	wg         sync.WaitGroup
	done       chan struct{}
	closeError error

	// Observability
	metrics Metrics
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
		state:          ServerCreated,
		done:           make(chan struct{}),
		controller:     controller,
		requestManager: reqsManager,
	}, nil
}

// Public lifecycle

func (s *UnixServer) Run(
	ctx context.Context,
) error {
	s.mtx.Lock()

	switch s.state {
	case ServerRunning:
		s.mtx.Unlock()
		return ErrServerAlreadyStarted

	case ServerStopped, ServerStopping:
		s.mtx.Unlock()
		return ErrServerClosed
	}

	listener, err := NewListener(s.SocketPath())
	if err != nil {
		s.mtx.Unlock()
		return fmt.Errorf(
			"new listener: %w",
			err,
		)
	}

	ctx, s.cancel = context.WithCancel(ctx)
	s.listener = listener
	s.transitionTo(ServerRunning)

	s.wg.Add(1)
	s.metrics.OnServerStarted()

	s.mtx.Unlock()

	s.logger.Info(
		"start unix server",
		zap.String("socket_path", s.SocketPath()),
	)

	stop := context.AfterFunc(ctx, func() {
		_ = s.Close()
	})
	defer stop()

	err = s.acceptLoop(ctx)
	s.wg.Done()

	err = errors.Join(err, s.Close())
	s.Wait()

	return err
}

func (s *UnixServer) Shutdown(
	ctx context.Context,
) error {
	err := s.Close()

	select {
	case <-ctx.Done():
		return errors.Join(
			err,
			ctx.Err(),
		)

	case <-s.done:
		return err
	}
}

func (s *UnixServer) Wait() {
	<-s.done
}

func (s *UnixServer) Close() error {
	s.mtx.Lock()
	defer s.mtx.Unlock()

	switch s.state {
	case ServerCreated:
		s.transitionTo(ServerStopped)
		close(s.done)

	case ServerRunning:
		s.transitionTo(ServerStopping)
		s.cancel()

		s.closeError = errors.Join(
			s.closeListener(),
			s.closeConnections(),
		)

		go func() {
			s.wg.Wait()

			s.mtx.Lock()
			defer s.mtx.Unlock()

			s.transitionTo(ServerStopped)
			close(s.done)
		}()
	}

	return s.closeError
}

// transitionTo must be called by method with holding s.mtx
func (s *UnixServer) transitionTo(
	next ServerState,
) bool {
	if !s.state.CanTransitionTo(next) {
		return false
	}

	s.state = next
	return true
}

func (s *UnixServer) State() ServerState {
	s.mtx.RLock()
	defer s.mtx.RUnlock()

	return s.state
}

func (s *UnixServer) ConnectionsCount() int {
	s.mtx.RLock()
	defer s.mtx.RUnlock()

	return len(s.conns)
}

func (s *UnixServer) IsRunning() bool {
	return s.State() == ServerRunning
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

func (s *UnixServer) acceptLoop(
	ctx context.Context,
) error {
	for {
		rawConn, err := s.listener.Accept()
		if err != nil {
			if errors.Is(err, net.ErrClosed) {
				return nil
			}

			s.metrics.OnAcceptError()

			return fmt.Errorf(
				"listener accept: %w",
				err,
			)
		}

		if !s.controller.TryAcquire() {
			s.logger.Debug(
				"max connection limit reached",
				zap.Int64("active", s.controller.Active()),
				zap.Int64("limit", s.controller.Limit()),
			)

			s.rejectConnection(rawConn)
			continue
		}

		s.registerConnection(ctx, rawConn)
	}
}

func (s *UnixServer) rejectConnection(
	rawConn net.Conn,
) {
	s.metrics.OnConnectionRejected()

	if err := rawConn.Close(); err != nil {
		s.logger.Error(
			"rejected connection close",
			zap.Error(err),
		)
	}
}

func (s *UnixServer) registerConnection(
	ctx context.Context,
	rawConn net.Conn,
) {
	s.mtx.Lock()
	defer s.mtx.Unlock()

	if s.state != ServerRunning {
		defer s.controller.Release()

		s.logger.Debug("server already closed")
		s.rejectConnection(rawConn)

		return
	}

	s.nextID++
	id := s.nextID

	conn := NewConnection(
		id,
		rawConn,
		s.config,
		&s.metrics,
	)

	s.conns[id] = conn
	s.metrics.OnConnectionAccepted()

	s.logger.Info(
		"add new connection",
		zap.Uint64("connection_id", id),
	)

	s.wg.Go(func() {
		defer s.controller.Release()

		s.serveConnection(ctx, conn)
	})
}

// closeListener must be called by method with holding s.mtx
func (s *UnixServer) closeListener() error {
	if s.listener == nil {
		return nil
	}

	err := s.listener.Close()
	if err != nil {
		s.logger.Error(
			"listener close",
			zap.Error(err),
			zap.String("listener_path", s.listener.Path()),
		)
	}

	return err
}

// closeConnections must be called by method with holding s.mtx
func (s *UnixServer) closeConnections() error {
	var err error

	for _, conn := range s.conns {
		if closeErr := conn.Close(); closeErr != nil {
			s.logger.Error(
				"connection close",
				zap.Error(closeErr),
				zap.Uint64("connection_id", conn.ID()),
			)

			err = errors.Join(err, closeErr)
		}
	}

	return err
}

func (s *UnixServer) ConnectionIDs() []uint64 {
	s.mtx.RLock()
	defer s.mtx.RUnlock()

	ids := make([]uint64, 0, len(s.conns))

	for id := range s.conns {
		ids = append(ids, id)
	}

	return ids
}
