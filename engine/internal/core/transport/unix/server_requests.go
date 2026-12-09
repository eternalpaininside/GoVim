package core_transport_unix

import (
	"context"
	"errors"
	"io"
	"net"

	core_logger "github.com/eternalpaininside/GoVim/engine/internal/core/logger"
	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
	request "github.com/eternalpaininside/GoVim/engine/internal/core/transport/request"
	"go.uber.org/zap"
)

func (s *UnixServer) serveConnection(
	ctx context.Context,
	conn *Connection,
) {
	defer s.removeConnection(conn)
	defer s.requestManager.CancelConnection(conn.ID())

	ctx, cancel := context.WithCancel(ctx)
	defer cancel()

	logger := s.logger.With(
		zap.Uint64("connection_id", conn.ID()),
	)

	for ctx.Err() == nil {
		message, err := conn.Read()
		if err != nil {
			switch {
			case errors.Is(err, io.EOF),
				errors.Is(err, net.ErrClosed),
				errors.Is(err, context.Canceled):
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

		if err := s.executeRequest(
			ctx,
			conn,
			message,
		); err != nil {
			s.logRequestError(
				logger,
				message.Header.RequestID,
				err,
			)
			return
		}
	}

	logger.Info("serve connection complete")
}

func (s *UnixServer) executeRequest(
	ctx context.Context,
	conn *Connection,
	message *protocol.Message,
) error {
	id := request.ID{
		ConnectionID: conn.ID(),
		RequestID:    uint64(message.Header.RequestID),
	}

	return s.requestManager.Execute(
		ctx,
		id,
		func(requestCtx context.Context) error {
			return s.handler.Handle(
				requestCtx,
				conn,
				message,
			)
		},
	)
}

func (s *UnixServer) logRequestError(
	logger *core_logger.Logger,
	requestID uint32,
	err error,
) {
	logger = logger.With(
		zap.Uint32("request_id", requestID),
	)

	switch {
	case errors.Is(err, request.ErrOverloaded):
		logger.Debug("request limit reached")

	case errors.Is(err, request.ErrDuplicateRequest):
		logger.Warn("duplicate request")

	case errors.Is(err, context.DeadlineExceeded):
		logger.Debug("request timed out")

	case errors.Is(err, context.Canceled):
		logger.Debug("request cancelled")

	default:
		s.metrics.OnHandlerError()

		logger.Error(
			"handler error",
			zap.Error(err),
		)
	}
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
