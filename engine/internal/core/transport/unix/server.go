package core_transport_unix

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net"
	"sync"
	"sync/atomic"

	core_logger "github.com/eternalpaininside/GoVim/engine/internal/core/logger"
	admission "github.com/eternalpaininside/GoVim/engine/internal/core/transport/admission"
	"go.uber.org/zap"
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
	done chan struct{}

	closeError error
	metrics    Metrics
	controller admission.AdmissionController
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

	controller := admission.NewController(int64(config.MaxConnections))

	return &UnixServer{
		config:     config,
		handler:    handler,
		conns:      make(map[uint64]*Connection),
		logger:     logger,
		cancel:     nil,
		done:       make(chan struct{}),
		controller: controller,
	}, nil
}

func (s *UnixServer) Run(
	ctx context.Context,
) error {
	s.mtx.Lock()

	if s.closed {
		s.mtx.Unlock()
		return ErrServerClosed
	}
	if s.started {
		s.mtx.Unlock()
		return ErrServerAlreadyStarted
	}

	ctx, s.cancel = context.WithCancel(ctx)

	listener, err := NewListener(
		s.config.SocketPath,
	)
	if err != nil {
		s.cancel()
		s.mtx.Unlock()
		return fmt.Errorf(
			"new listener: %w",
			err,
		)
	}

	s.listener = listener
	s.started = true

	s.metrics.OnServerStarted()

	chErr := make(chan error, 1)
	s.wg.Go(func() {
		defer close(chErr)

		s.logger.Info(
			"start unix server",
			zap.String("socket path", s.config.SocketPath),
		)

		if errLoop := s.acceptLoop(
			ctx,
		); errLoop != nil {
			chErr <- errLoop
		}
	})

	s.mtx.Unlock()

	select {
	case <-ctx.Done():
	case runErr := <-chErr:
		if runErr != nil {
			err = fmt.Errorf(
				"server accept loop: %w",
				runErr,
			)
		}
	}

	s.logger.Info("shutdown unix server")

	shutdownContext, cancel := context.WithTimeout(
		context.Background(),
		s.config.ShutdownTimeout,
	)
	defer cancel()

	if errShutdown := s.Shutdown(
		shutdownContext,
	); errShutdown != nil {
		err = errors.Join(err, fmt.Errorf(
			"shutdown unix server: %w",
			errShutdown,
		))
	} else {
		s.logger.Info("unix server stopped")
	}

	select {
	case runErr := <-chErr:
		if runErr != nil {
			err = errors.Join(err, fmt.Errorf(
				"server accept loop: %w",
				runErr,
			))
		}
	default:
	}

	return err
}

func (s *UnixServer) Shutdown(
	ctx context.Context,
) error {
	err := s.Close()

	s.once.Do(func() {
		go func() {
			s.wg.Wait()
			close(s.done)
		}()
	})

	select {
	case <-ctx.Done():
		return errors.Join(err, ctx.Err())

	case <-s.done:
		return err
	}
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

		if s.controller.TryAcquire() {
			s.metrics.OnConnectionRejected()

			s.logger.Debug(
				"max connection limit reached",
				zap.Int64("acitve", s.controller.Active()),
				zap.Int64("limit", s.controller.Limit())
			)

			if err := rawConn.Close(); err != nil {
				s.logger.Error(
					"rejected connection close",
					zap.Error(err),
				)
			}
			continue
		}

		s.registerConnection(
			ctx,
			rawConn,
		)
	}
}

func (s *UnixServer) registerConnection(
	ctx context.Context,
	rawConn net.Conn,
) {
	s.mtx.Lock()
	defer s.mtx.Unlock()

	if s.closed {
		defer s.controller.Release()

		s.metrics.OnConnectionRejected()

		s.logger.Debug("server already closed")

		if err := rawConn.Close(); err != nil {
			s.logger.Error(
				"raw connection close",
				zap.Error(err),
			)
		}
		return
	}


	id := s.nextID.Add(1)
	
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
		zap.Uint64("connection_id", conn.ID()),
	)

	s.wg.Go(func() {
		defer s.controller.Release()

		s.serveConnection(
			ctx,
			conn,
		)
	})
}

func (s *UnixServer) serveConnection(
	ctx context.Context,
	conn *Connection,
) {
	defer s.removeConnection(conn)
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()

	logger := s.logger.With(
		zap.Uint64("connection_id", conn.ID()),
	)

	for {
		if err := ctx.Err(); err != nil {
			break
		}

		message, err := conn.Read()
		if err != nil {
			switch {
			case errors.Is(err, io.EOF):
				return
			case errors.Is(err, net.ErrClosed):
				return
			case errors.Is(err, context.Canceled):
				return
			default:
				logger.Error(
					"connection read error",
					zap.Error(err),
				)
				return
			}
		}

		if ctx.Err() != nil {
			return
		}

		if err = s.handler.Handle(
			ctx,
			conn,
			message,
		); err != nil {
			s.metrics.OnHandlerError()

			logger.Error(
				"handler error",
				zap.Error(err),
			)
			return
		}
	}

	logger.Info("serve connection complete")
}

func (s *UnixServer) removeConnection(
	conn *Connection,
) {
	conn.Close()

	s.mtx.Lock()
	defer s.mtx.Unlock()

	delete(s.conns, conn.ID())
	s.metrics.OnConnectionClosed()

	s.logger.Debug(
		"remove connection",
		zap.Uint64("connection_id", conn.ID()),
	)
}

func (s *UnixServer) Close() error {
	s.mtx.Lock()

	if s.closed {
		err := s.closeError
		s.mtx.Unlock()
		return err
	}

	s.closed = true
	if s.cancel != nil {
		s.cancel()
	}

	var err error
	if s.listener != nil {
		if errClose := s.listener.Close(); errClose != nil {
			s.logger.Error(
				"server listener close",
				zap.Error(errClose),
				zap.String("listener_path", s.listener.Path()),
			)
			err = errClose
		}
	}

	for _, conn := range s.conns {
		if errConn := conn.Close(); errConn != nil {
			s.logger.Error(
				"connection close",
				zap.Error(errConn),
				zap.Uint64("connection_id", conn.ID()),
			)
			err = errors.Join(err, errConn)
		}
	}

	s.closeError = err
	s.mtx.Unlock()
	return err
}

func (s *UnixServer) Wait() {
	s.wg.Wait()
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
