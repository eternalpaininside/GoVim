package core_transport_unix

import (
	"context"
	"errors"
	"io"
	"net"

	core_logger "github.com/eternalpaininside/GoVim/engine/internal/core/logger"
	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
	request "github.com/eternalpaininside/GoVim/engine/internal/core/transport/request"
	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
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

	var (
		message  protocol.Message
		response protocol.Message
	)

	for ctx.Err() == nil {
		if err := conn.ReadInto(
			&message,
		); err != nil {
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

		if message.Header.Type != protocol.TypeRequest {
			logger.Warn("unexpected message type")
			return
		}

		if err := s.executeRequest(
			ctx,
			conn,
			&message,
			&response,
		); err != nil {
			logger.Error(
				"response write error",
				zap.Uint32(
					"request_id",
					message.Header.RequestID,
				),
				zap.Error(err),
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
	dest *protocol.Message,
) error {
	id := request.ID{
		ConnectionID: conn.ID(),
		RequestID:    uint64(message.Header.RequestID),
	}

	payload, err := s.requestManager.Execute(
		ctx,
		id,
		message.Payload,
		s.handler,
	)

	response := rpc.Response{
		Status:  rpc.StatusOK,
		Payload: payload,
	}

	if err != nil {
		s.logRequestError(
			s.logger.With(
				zap.Uint64("connection_id", conn.ID()),
			),
			message.Header.RequestID,
			err,
		)

		response = rpc.ErrorResponse(err)
	}

	return s.writeResponse(
		conn,
		message.Header.RequestID,
		response,
		dest,
	)
}

func (s *UnixServer) writeResponse(
	conn *Connection,
	requestID uint32,
	response rpc.Response,
	dest *protocol.Message,
) error {
	if len(response.Payload) >
		protocol.MaxPayloadSize-rpc.StatusCodeSize {
		return protocol.ErrPayloadTooLarge
	}

	size := response.Size()

	if cap(dest.Payload) < size {
		dest.Payload = make([]byte, size)
	} else {
		dest.Payload = dest.Payload[:size]
	}

	if _, err := rpc.EncodeResponseInto(
		dest.Payload,
		response,
	); err != nil {
		return err
	}

	dest.Header = protocol.NewHeader(
		protocol.TypeResponse,
		requestID,
		uint32(size),
	)

	return conn.Write(dest)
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
