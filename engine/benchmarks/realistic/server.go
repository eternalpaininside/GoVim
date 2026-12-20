package realistic

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"time"

	core_logger "github.com/eternalpaininside/GoVim/engine/internal/core/logger"
	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
	unix "github.com/eternalpaininside/GoVim/engine/internal/core/transport/unix"

	"go.uber.org/zap"
)

var (
	EchoMethod        = rpc.NewMethodID(1, 1)
	DelayedEchoMethod = rpc.NewMethodID(1, 2)
)

const EchoDelay = 50 * time.Millisecond

type Server struct {
	server *unix.UnixServer

	dir    string
	cancel context.CancelFunc
	done   chan struct{}

	runErr error
}

func echoHandler(
	_ context.Context,
	payload []byte,
) ([]byte, error) {
	return payload, nil
}

func delayedEchoHandler(
	ctx context.Context,
	payload []byte,
) ([]byte, error) {
	timer := time.NewTimer(EchoDelay)
	defer timer.Stop()

	select {
	case <-ctx.Done():
		return nil, ctx.Err()

	case <-timer.C:
		return payload, nil
	}
}

func (s *Server) SocketPath() string {
	return s.server.SocketPath()
}

func (s *Server) Close() error {
	s.cancel()

	<-s.done

	return errors.Join(
		s.runErr,
		os.RemoveAll(s.dir),
	)
}

func StartServer(
	ctx context.Context,
	config WorkloadConfig,
) (*Server, error) {
	if err := config.Validate(); err != nil {
		return nil, err
	}

	dir, err := os.MkdirTemp("/tmp", "gv-real-")
	if err != nil {
		return nil, err
	}

	server, err := createServer(dir, config)
	if err != nil {
		_ = os.RemoveAll(dir)
		return nil, err
	}

	runCtx, cancel := context.WithCancel(ctx)

	s := &Server{
		server: server,
		dir:    dir,
		cancel: cancel,
		done:   make(chan struct{}),
	}

	go func() {
		defer close(s.done)
		s.runErr = server.Run(runCtx)
	}()

	if err := s.waitReady(ctx); err != nil {
		return nil, errors.Join(err, s.Close())
	}

	return s, nil
}

func (s *Server) waitReady(ctx context.Context) error {
	ctx, cancel := context.WithTimeout(
		ctx,
		5*time.Second,
	)
	defer cancel()

	ticker := time.NewTicker(time.Millisecond)
	defer ticker.Stop()

	for {
		if s.server.IsRunning() {
			return nil
		}

		select {
		case <-ctx.Done():
			return ctx.Err()

		case <-s.done:
			return errors.Join(
				errors.New("server stopped during startup"),
				s.runErr,
			)

		case <-ticker.C:
		}
	}
}

func createServer(
	dir string,
	config WorkloadConfig,
) (*unix.UnixServer, error) {
	router := rpc.NewRouter()

	if err := router.Register(
		EchoMethod,
		echoHandler,
	); err != nil {
		return nil, err
	}

	if err := router.Register(
		DelayedEchoMethod,
		delayedEchoHandler,
	); err != nil {
		return nil, err
	}

	return unix.NewServer(
		unix.Config{
			SocketPath: filepath.Join(dir, "s.sock"),

			MaxConnections: config.MaxClients,
			MaxConcurrentRequests: int64(config.MaxClients) *
				DefaultMaxInFlight,

			RequestTimeout:  0,
			ReadTimeout:     0,
			WriteTimeout:    5 * time.Second,
			EventTimeout:    5 * time.Second,
			ShutdownTimeout: 5 * time.Second,

			OutBoundQueueCapacity: 64,
		},
		&core_logger.Logger{
			Logger: zap.NewNop(),
		},
		router,
	)
}
