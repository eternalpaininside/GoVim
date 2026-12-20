package core_transport_unix

import (
	"context"
	"fmt"
	"net"
	"os"
	"path/filepath"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	core_logger "github.com/eternalpaininside/GoVim/engine/internal/core/logger"
	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
	"go.uber.org/zap"
)

func BenchmarkUnixServer_RPCRoundTrip(b *testing.B) {
	sizes := []int{
		0,
		64,
		1024,
		4 * 1024,
		64 * 1024,
	}

	clients := []int{1, 8, 16, 32}

	for _, size := range sizes {
		for _, count := range clients {
			b.Run(
				fmt.Sprintf("Size=%d/Clients=%d", size, count),
				func(b *testing.B) {
					benchmarkRPCRoundTrip(b, size, count)
				},
			)
		}
	}
}

func benchmarkRPCRoundTrip(
	b *testing.B,
	size int,
	clients int,
) {
	router := rpc.NewRouter()
	method := rpc.NewMethodID(1, 1)

	if err := router.Register(
		method,
		func(
			_ context.Context,
			payload []byte,
		) ([]byte, error) {
			return payload, nil
		},
	); err != nil {
		b.Fatal(err)
	}

	server := startRPCBenchmarkServer(
		b,
		router,
		clients,
	)

	payload, err := rpc.Encode(rpc.Call{
		ID:      method,
		Payload: make([]byte, size),
	})
	if err != nil {
		b.Fatal(err)
	}

	connections := make([]net.Conn, clients)

	for i := range connections {
		conn, err := net.DialTimeout(
			"unix",
			server.SocketPath(),
			time.Second,
		)
		if err != nil {
			b.Fatal(err)
		}

		connections[i] = conn

		b.Cleanup(func() {
			_ = conn.Close()
		})
	}

	var operations atomic.Uint64
	var wg sync.WaitGroup

	start := make(chan struct{})

	b.ReportAllocs()
	b.SetBytes(int64(size) * 2)

	b.ResetTimer()

	for _, conn := range connections {
		wg.Go(func() {
			reader := protocol.NewReader(conn)
			writer := protocol.NewWriter(conn)

			message, err := protocol.NewMessage(
				protocol.TypeRequest,
				0,
				payload,
			)
			if err != nil {
				b.Error(err)
				return
			}

			var response protocol.Message

			<-start

			for {
				id := operations.Add(1)

				if id > uint64(b.N) {
					return
				}

				message.Header.RequestID = uint32(id)

				if err := writer.WriteMessage(message); err != nil {
					b.Error(err)
					return
				}

				if err := reader.ReadMessageInto(
					&response,
				); err != nil {
					b.Error(err)
					return
				}

				if response.Header.Type != protocol.TypeResponse ||
					response.Header.RequestID != uint32(id) {
					b.Error("unexpected response header")
					return
				}

				result, err := rpc.DecodeResponse(
					response.Payload,
				)
				if err != nil {
					b.Error(err)
					return
				}

				if !result.IsSuccess() ||
					len(result.Payload) != size {
					b.Error("unexpected RPC response")
					return
				}
			}
		})
	}

	close(start)

	wg.Wait()

	b.StopTimer()
}

func startRPCBenchmarkServer(
	b *testing.B,
	handler Handler,
	clients int,
) *UnixServer {
	b.Helper()

	dir, err := os.MkdirTemp("/tmp", "gv-bench-")
	if err != nil {
		b.Fatal(err)
	}

	b.Cleanup(func() {
		_ = os.RemoveAll(dir)
	})

	logger := &core_logger.Logger{
		Logger: zap.NewNop(),
	}

	config := Config{
		SocketPath:            filepath.Join(dir, "s.sock"),
		MaxConnections:        clients,
		MaxConcurrentRequests: int64(clients),
		RequestTimeout:        0,
		ReadTimeout:           0,
		WriteTimeout:          5 * time.Second,
		ShutdownTimeout:       5 * time.Second,
	}

	server, err := NewServer(config, logger, handler)
	if err != nil {
		b.Fatal(err)
	}

	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})

	go func() {
		defer close(done)

		if err := server.Run(ctx); err != nil {
			b.Error(err)
		}
	}()

	b.Cleanup(func() {
		cancel()

		select {
		case <-done:
		case <-time.After(5 * time.Second):
			b.Error("server shutdown timeout")
		}
	})

	timer := time.NewTimer(3 * time.Second)
	defer timer.Stop()

	ticker := time.NewTicker(time.Millisecond)
	defer ticker.Stop()

	for !server.IsRunning() {
		select {
		case <-timer.C:
			b.Fatal("server startup timeout")

		case <-ticker.C:
		}
	}

	return server
}
