package main

import (
	"context"
	"flag"
	"log"
	"os"
	"os/signal"
	"syscall"
	"time"

	core_logger "github.com/eternalpaininside/GoVim/engine/internal/core/logger"
	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
	unix "github.com/eternalpaininside/GoVim/engine/internal/core/transport/unix"

	"go.uber.org/zap"
)

func main() {
	socketPath := flag.String("socket", "", "Unix socket path")
	clients := flag.Int("clients", 1, "Maximum clients")

	flag.Parse()

	router := rpc.NewRouter()

	err := router.Register(
		rpc.NewMethodID(1, 1),
		func(
			_ context.Context,
			payload []byte,
		) ([]byte, error) {
			return payload, nil
		},
	)
	if err != nil {
		log.Fatal(err)
	}

	logger := &core_logger.Logger{
		Logger: zap.NewNop(),
	}

	server, err := unix.NewServer(
		unix.Config{
			SocketPath: *socketPath,

			MaxConnections:        *clients,
			MaxConcurrentRequests: int64(*clients),

			OutBoundQueueCapacity: 64,

			RequestTimeout:  0,
			ReadTimeout:     0,
			EventTimeout:    10 * time.Second,
			WriteTimeout:    5 * time.Second,
			ShutdownTimeout: 5 * time.Second,
		},
		logger,
		router,
	)
	if err != nil {
		log.Fatal(err)
	}

	ctx, cancel := signal.NotifyContext(
		context.Background(),
		os.Interrupt,
		syscall.SIGTERM,
	)
	defer cancel()

	if err := server.Run(ctx); err != nil {
		log.Fatal(err)
	}
}
