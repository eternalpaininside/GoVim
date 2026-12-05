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

type Server struct {
	config  Config
	handler Handler

	listener *Listener

	mtx   sync.RWMutex
	conns map[uint64]*Connection

	nextID atomic.Uint64

	started bool
	closed  bool

	ctx    context.Context
	cancel context.CancelFunc

	logger *core_logger.Logger

	wg sync.WaitGroup
}

// NewServer creates a new Server.
func NewServer(
	config Config,
	logger *core_logger.Logger,
	handler Handler,
) (*Server, error) {
	if err := config.Validate(); err != nil {
		return nil, fmt.Errorf(
			"config validate: %w",
			err,
		)
	}

	if handler == nil {
		return nil, ErrNilHandler
	}

	ctx, cancel := context.WithCancel(
		context.Background(),
	)

	return &Server{
		config:  config,
		handler: handler,
		conns:   make(map[uint64]*Connection),
		ctx:     ctx,
		cancel:  cancel,
		logger: logger,
	}, nil
}

func (s *Server) ListenAndServe() error {
	s.mtx.Lock()

	if s.closed {
		s.mtx.Unlock()
		return ErrServerClosed
	}
	if s.started {
		s.mtx.Unlock()
		return ErrServerAlreadyStarted
	}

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

	return s.acceptLoop(listener)
}

func (s *Server) acceptLoop(
	listener *Listener,
) error {
	for {
		rawConn, err := listener.Accept()
		if err != nil {
			if errors.Is(err, net.ErrClosed) {
				return nil
			}
			return fmt.Errorf(
				"listener accept: %w",
				err,
			)
		}

		s.registerConnection(rawConn)
	}
}

func (s *Server) registerConnection(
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
			s.serveConnection(conn)
		},
	)
}

func (s *Server) serveConnection(
	conn *Connection,
) {
	defer s.removeConnection(conn)

	ctx, cancel := context.WithCancel(
		s.ctx,
	)
	defer cancel()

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

func (s *Server) removeConnection(
	conn *Connection,
) {
	conn.Close()

	s.mtx.Lock()
	defer s.mtx.Unlock()

	delete(s.conns, conn.ID())
}

func (s *Server) Close() error {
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

func (s *Server) Wait() {
	s.wg.Wait()
}

func (s *Server) ConnectionsCount() int {
	s.mtx.RLock()
	defer s.mtx.RUnlock()

	return len(s.conns)
}

func (s *Server) IsRunning() bool {
	s.mtx.RLock()
	defer s.mtx.RUnlock()

	return s.started &&
		!s.closed
}

func (s *Server) SocketPath() string {
	return s.config.SocketPath
}
