package core_transport_unix

import (
	"context"
	"errors"
	"fmt"
	"net"

	"go.uber.org/zap"
)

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

		if !s.admitConnection(rawConn) {
			continue
		}

		s.registerConnection(ctx, rawConn)
	}
}

func (s *UnixServer) admitConnection(
	rawConn net.Conn,
) bool {
	if s.controller.TryAcquire() {
		return true
	}

	s.logger.Debug(
		"max connection limit reached",
		zap.Int64("active", s.controller.Active()),
		zap.Int64("limit", s.controller.Limit()),
	)

	s.rejectConnection(rawConn)

	return false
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

	if s.closed {
		defer s.controller.Release()

		s.logger.Debug("server already closed")
		s.rejectConnection(rawConn)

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
		zap.Uint64("connection_id", id),
	)

	s.wg.Go(func() {
		defer s.controller.Release()

		s.serveConnection(ctx, conn)
	})
}
