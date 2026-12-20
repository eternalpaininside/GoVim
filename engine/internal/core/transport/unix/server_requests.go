package core_transport_unix

import (
	"context"
	"errors"
	"fmt"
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

	go func() {
		if err := conn.writeLoop(); err != nil {
			err = errors.Join(
				err,
				conn.Close(),
			)

			if errors.Is(err, net.ErrClosed) ||
				errors.Is(err, ErrConnectionClosed) {
				logger.Debug(
					"write loop stopped",
					zap.Error(err),
				)
			} else {
				logger.Error(
					"write loop failed",
					zap.Error(err),
				)
			}

		}
	}()

	var wg sync.WaitGroup

	defer func() {
		cancel()
		s.requestManager.CancelConnection(conn.ID())
		if err := conn.Close(); err != nil {
			logger.Warn(
				"connection close error in cleanup func",
				zap.Error(err),
			)
		}

		conn.waitWriter()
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

		switch message.Header.Type {
		case protocol.TypeCancel:
			s.requestManager.Cancel(request.ID{
				ConnectionID: conn.ID(),
				RequestID:    uint64(message.Header.RequestID),
			})
			s.pool.Release(message)

			continue
		case protocol.TypeRequest:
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

				dest := s.pool.Acquire()
				err = s.prepareResponse(
					dest,
					message.Header.RequestID,
					rpc.ErrorResponse(err),
				)
				s.pool.Release(message)
				if err != nil {
					s.pool.Release(dest)
					return
				}

				if err := s.enqueueResponse(conn, dest); err != nil {
					s.pool.Release(dest)
					return
				}

				continue
			}

			wg.Add(1)

			go s.handleRequest(
				&wg,
				conn,
				req,
				message,
				logger,
			)

		default:
			logger.Warn("unexpected message type",
				zap.Uint8("message_type", uint8(message.Header.Type)),
			)
			s.pool.Release(message)

			return
		}
	}
}

func (s *UnixServer) handleRequest(
	wg *sync.WaitGroup,
	conn *Connection,
	req *request.Request,
	message *protocol.Message,
	logger *core_logger.Logger,
) {
	defer wg.Done()
	defer s.pool.Release(message)

	if err := s.executeRequest(
		conn,
		req,
		message,
	); err != nil {
		err = errors.Join(
			err,
			conn.Close(),
		)
		logger.Error(
			"response write error",
			zap.Uint32(
				"request_id",
				message.Header.RequestID,
			),
			zap.Error(err),
		)
	}
}

func (s *UnixServer) executeRequest(
	conn *Connection,
	req *request.Request,
	message *protocol.Message,
) error {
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

	if err = conn.reserveOutbound(); err != nil {
		s.requestManager.Release(req)

		return fmt.Errorf(
			"reserve outbound: %w",
			err,
		)
	}

	dest := s.pool.Acquire()

	err = s.prepareResponse(
		dest,
		message.Header.RequestID,
		response,
	)

	s.requestManager.Release(req)

	if err != nil {
		s.pool.Release(dest)
		conn.releaseOutbound()

		return fmt.Errorf(
			"prepare response: %w",
			err,
		)
	}

	if err := conn.enqueueReserved(outboundMessage{
		message: dest,
		pool:    &s.pool,
	}); err != nil {
		s.pool.Release(dest)
		conn.releaseOutbound()

		return fmt.Errorf(
			"enqueue response: %w",
			err,
		)
	}

	return nil
}

func (s *UnixServer) prepareResponse(
	dest *protocol.Message,
	requestID uint32,
	response rpc.Response,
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

	dest.Header = protocol.NewHeader(protocol.TypeResponse,
		requestID,
		uint32(size),
	)

	return nil
}

func (s *UnixServer) enqueueResponse(
	conn *Connection,
	message *protocol.Message,
) error {
	return conn.enqueue(outboundMessage{
		message: message,
		pool:    &s.pool,
	})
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
	logger := s.logger.With(
		zap.Uint64("connection_id", conn.ID()),
	)
	if err := conn.Close(); err != nil {
		logger.Warn(
			"in remove connection close conncection was failed",
			zap.Error(err),
		)
	}

	s.mtx.Lock()
	defer s.mtx.Unlock()

	delete(s.conns, conn.ID())
	s.metrics.OnConnectionClosed()

	logger.Debug(
		"remove connection",
		zap.Uint64("connection_id", conn.ID()),
	)
}
