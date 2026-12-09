package core_transport_unix

import (
	"context"
	"errors"
	"fmt"

	"go.uber.org/zap"
)

func (s *UnixServer) Run(
	ctx context.Context,
) error {
	ctx, errCh, err := s.start(ctx)
	if err != nil {
		return err
	}

	select {
	case <-ctx.Done():
	case err = <-errCh:
	}

	s.logger.Info("shutdown unix server")

	shutdownCtx, cancel := context.WithTimeout(
		context.Background(),
		s.config.ShutdownTimeout,
	)
	defer cancel()

	if shutdownErr := s.Shutdown(shutdownCtx); shutdownErr != nil {
		err = errors.Join(err, fmt.Errorf(
			"shutdown unix server: %w",
			shutdownErr,
		))
	} else {
		s.logger.Info("unix server stopped")
	}

	select {
	case acceptErr := <-errCh:
		err = errors.Join(err, acceptErr)
	default:
	}

	return err
}

func (s *UnixServer) start(
	ctx context.Context,
) (context.Context, <-chan error, error) {
	s.mtx.Lock()
	defer s.mtx.Unlock()

	if s.closed {
		return nil, nil, ErrServerClosed
	}

	if s.started {
		return nil, nil, ErrServerAlreadyStarted
	}

	listener, err := NewListener(s.config.SocketPath)
	if err != nil {
		return nil, nil, fmt.Errorf(
			"new listener: %w",
			err,
		)
	}

	ctx, s.cancel = context.WithCancel(ctx)

	s.listener = listener
	s.started = true

	s.metrics.OnServerStarted()

	errCh := make(chan error, 1)

	s.wg.Go(func() {
		defer close(errCh)
		s.runAcceptLoop(ctx, errCh)
	})

	return ctx, errCh, nil
}

func (s *UnixServer) runAcceptLoop(
	ctx context.Context,
	errCh chan<- error,
) {
	s.logger.Info(
		"start unix server",
		zap.String("socket_path", s.config.SocketPath),
	)

	if err := s.acceptLoop(ctx); err != nil {
		errCh <- fmt.Errorf(
			"server accept loop: %w",
			err,
		)
	}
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

func (s *UnixServer) Wait() {
	s.wg.Wait()
}

func (s *UnixServer) Close() error {
	s.mtx.Lock()
	defer s.mtx.Unlock()

	if s.closed {
		return s.closeError
	}

	s.closed = true

	if s.cancel != nil {
		s.cancel()
	}

	s.closeError = errors.Join(
		s.closeListener(),
		s.closeConnections(),
	)

	return s.closeError
}

func (s *UnixServer) closeListener() error {
	if s.listener == nil {
		return nil
	}

	err := s.listener.Close()
	if err != nil {
		s.logger.Error(
			"server listener close",
			zap.Error(err),
			zap.String(
				"listener_path",
				s.listener.Path(),
			),
		)
	}

	return err
}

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
