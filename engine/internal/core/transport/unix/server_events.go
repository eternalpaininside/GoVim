package core_transport_unix

import (
	"context"
	"errors"
	"fmt"
	"sync/atomic"

	core_protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
)

func (s *UnixServer) SendEvent(
	ctx context.Context,
	connectionID uint64,
	event rpc.Event,
) error {
	if err := ctx.Err(); err != nil {
		return err
	}

	s.mtx.RLock()

	if s.state != ServerRunning {
		s.mtx.RUnlock()
		return ErrServerClosed
	}

	conn, ok := s.conns[connectionID]

	s.mtx.RUnlock()

	if !ok {
		return ErrConnectionNotFound
	}

	if err := conn.reserveOutbound(); err != nil {
		return fmt.Errorf(
			"reserve outbound: %w",
			err,
		)
	}

	message := s.pool.Acquire()

	if err := s.prepareEvent(
		message,
		event,
	); err != nil {
		s.pool.Release(message)
		conn.releaseOutbound()

		return fmt.Errorf(
			"prepare event: %w",
			err,
		)
	}

	done := make(chan error, 1)
	if err := ctx.Err(); err != nil {
		s.pool.Release(message)
		conn.releaseOutbound()

		return err
	}

	if err := conn.enqueueReserved(outboundMessage{
		message: message,
		done:    done,
		pool:    &s.pool,
	}); err != nil {
		s.pool.Release(message)
		conn.releaseOutbound()

		return fmt.Errorf(
			"enqueue event: %w",
			err,
		)
	}

	select {
	case <-ctx.Done():
		return ctx.Err()

	case err := <-done:
		return err
	}
}

func (s *UnixServer) prepareEvent(
	dest *core_protocol.Message,
	event rpc.Event,
) error {
	size := event.Size()
	if size > core_protocol.MaxPayloadSize {
		return core_protocol.ErrPayloadTooLarge
	}

	if cap(dest.Payload) < size {
		dest.Payload = make([]byte, size)
	} else {
		dest.Payload = dest.Payload[:size]
	}

	if err := rpc.EncodeInto(dest.Payload, event); err != nil {
		return fmt.Errorf(
			"encode event into: %w",
			err,
		)
	}

	dest.Header = core_protocol.NewHeader(
		core_protocol.TypeEvent,
		0,
		uint32(size),
	)

	return nil
}

func (s *UnixServer) Broadcast(
	ctx context.Context,
	event rpc.Event,
) error {
	if err := ctx.Err(); err != nil {
		return err
	}

	ctx, cancel := context.WithTimeout(
		ctx,
		s.config.EventTimeout,
	)
	defer cancel()

	s.mtx.RLock()

	if s.state != ServerRunning {
		s.mtx.RUnlock()
		return ErrServerClosed
	}

	conns := make(
		[]*Connection,
		0,
		len(s.conns),
	)

	for _, conn := range s.conns {
		conns = append(conns, conn)
	}

	s.mtx.RUnlock()

	if len(conns) == 0 {
		return nil
	}

	message := s.pool.Acquire()

	if err := s.prepareEvent(message, event); err != nil {
		s.pool.Release(message)

		return fmt.Errorf(
			"prepare event: %w",
			err,
		)
	}

	var refs atomic.Int64
	refs.Store(1)

	done := make(chan error, len(conns))
	release := func() {
		if refs.Add(-1) == 0 {
			s.pool.Release(message)
		}
	}
	defer release()

	var (
		pending int
		resErr  error
	)

	for _, conn := range conns {
		if err := ctx.Err(); err != nil {
			return errors.Join(resErr, err)
		}

		refs.Add(1)

		err := conn.enqueue(outboundMessage{
			message: message,
			release: release,
			done:    done,
		})
		if err != nil {
			release()

			resErr = errors.Join(
				resErr,
				fmt.Errorf(
					"connection %d: %w",
					conn.ID(),
					err,
				),
			)

			continue
		}

		pending++
	}

	for range pending {
		select {
		case <-ctx.Done():
			return errors.Join(
				resErr,
				ctx.Err(),
			)

		case err := <-done:
			resErr = errors.Join(resErr, err)
		}
	}

	return resErr
}
