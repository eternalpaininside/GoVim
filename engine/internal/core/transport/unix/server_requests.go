package core_transport_unix

import (
	"context"
	"errors"
	"io"
	"net"
	"sync"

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
	ctx, cancel := context.WithCancel(ctx)

	logger := s.logger.With(
		zap.Uint64("connection_id", conn.ID()),
	)
	var wg sync.WaitGroup

	defer func() {
		cancel()
		s.requestManager.CancelConnection(conn.ID())

		conn.Close()
		wg.Wait()

		s.removeConnection(conn)
		logger.Info("serve connection complete")
	}()

	for ctx.Err() == nil {
		message := s.pool.Acquire()
		if err := conn.ReadInto(
			message,
		); err != nil {
			s.pool.Release(message)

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

		if message.Header.Type != protocol.TypeRequest {
			logger.Warn(
				"unexpected message type",
				zap.Uint8("message_type", uint8(message.Header.Type)),
				zap.Uint8("expected_type", uint8(protocol.TypeRequest)),
			)
			s.pool.Release(message)

			return
		}

		req, err := s.requestManager.Admit(
			ctx,
			request.ID{
				ConnectionID: conn.ID(),
				RequestID:    uint64(message.Header.RequestID),
			},
		)
		if err != nil {
			s.logRequestError(
				logger.With(
					zap.Uint32(
						"request_id",
						message.Header.RequestID,
					),
				),
				err,
			)
			writeErr := s.writeResponse(
				conn,
				message.Header.RequestID,
				rpc.ErrorResponse(err),
			)

			s.pool.Release(message)

			if writeErr != nil {
				return
			}

			continue
		}

		wg.Go(func() {
			defer s.pool.Release(message)

			if err := s.executeRequest(
				conn,
				req,
				message,
			); err != nil {
				logger.Error(
					"response write error",
					zap.Uint32(
						"request_id",
						message.Header.RequestID,
					),
					zap.Error(err),
				)

				conn.Close()
			}
		})
	}
}

func (s *UnixServer) executeRequest(
	conn *Connection,
	req *request.Request,
	message *protocol.Message,
) error {
	defer s.requestManager.Release(req)

	payload, err := s.requestManager.Execute(
		req,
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
				zap.Uint64(
					"connection_id",
					conn.ID(),
				),
				zap.Uint32(
					"request_id",
					message.Header.RequestID,
				),
			),
			err,
		)

		response = rpc.ErrorResponse(err)
	}

	return s.writeResponse(
		conn,
		message.Header.RequestID,
		response,
	)
}

func (s *UnixServer) writeResponse(
	conn *Connection,
	requestID uint32,
	response rpc.Response,
) error {
	if len(response.Payload) >
		protocol.MaxPayloadSize-rpc.StatusCodeSize {
		return protocol.ErrPayloadTooLarge
	}

	dest := s.pool.Acquire()
	defer s.pool.Release(dest)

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
	err error,
) {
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
