package core_transport_unix

import (
	"context"
	"errors"
	"fmt"
	"net"
	"sync"
	"sync/atomic"

	core_logger "github.com/eternalpaininside/GoVim/engine/internal/core/logger"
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

	wg sync.WaitGroup
}

// NewServer creates a new Server.
func NewServer(
	config Config,
	logger *core_logger.Logger,
	handler Handler,
) (*UnixServer, error) {
	if err := config.Validate(); err != nil {
		return nil, fmt.Errorf(
			"config validate: %w",
			err,
		)
	}

	if handler == nil {
		return nil, ErrNilHandler
	}

	return &UnixServer{
		config:  config,
		handler: handler,
		conns:   make(map[uint64]*Connection),
		logger: logger,
		cancel: nil,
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
		s.mtx.Unlock()
		return fmt.Errorf(
			"new listener: %w",
			err,
		)
	}

	s.listener = listener
	s.started = true

	s.wg.Add(1)
	s.mtx.Unlock()

	defer s.wg.Done()
	defer s.Close()

	return s.acceptLoop(ctx)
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
			return fmt.Errorf(
				"listener accept: %w",
				err,
			)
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

	if s.closed ||
		len(s.conns) >= s.config.MaxConnections {
		rawConn.Close()
		return
	}

	id := s.nextID.Add(1)
	conn := NewConnection(
		id,
		rawConn,
		s.config,
	)
	s.conns[id] = conn

	s.wg.Go(
		func() {
			s.serveConnection(
				ctx,
				conn,
			)
		},
	)
}

func (s *UnixServer) serveConnection(
	ctx context.Context,
	conn *Connection,
) {
	defer s.removeConnection(conn)

	for {
		message, err := conn.Read()
		if err != nil {
			return
		}

		if err = s.handler.Handle(
			ctx,
			conn,
			message,
		); err != nil {
			return
		}
	}
}

func (s *UnixServer) removeConnection(
	conn *Connection,
) {
	conn.Close()

	s.mtx.Lock()
	defer s.mtx.Unlock()

	delete(s.conns, conn.ID())
}

func (s *UnixServer) Close() error {
	s.mtx.Lock()

	if s.closed {
		s.mtx.Unlock()
		return nil
	}

	s.closed = true
	s.cancel()

	var err error
	if s.listener != nil {
		err = s.listener.Close()
	}

	for _, conn := range s.conns {
		conn.Close()
	}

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
