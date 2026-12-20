package core_transport_unix

import (
	"context"
	"fmt"
	"net"
	"os"
	"path/filepath"
	"testing"
	"time"

	core_logger "github.com/eternalpaininside/GoVim/engine/internal/core/logger"
	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
	"go.uber.org/zap"
)

func startBenchmarkServer(b *testing.B) *UnixServer {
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

	cfg := Config{
		SocketPath:            filepath.Join(dir, "s.sock"),
		MaxConnections:        128,
		MaxConcurrentRequests: 128,
		RequestTimeout:        0,
		ReadTimeout:           0,
		WriteTimeout:          5 * time.Second,
		ShutdownTimeout:       5 * time.Second,
	}

	server, err := NewServer(
		cfg,
		logger,
		testHandlerFunc(echoHandler),
	)
	if err != nil {
		b.Fatal(err)
	}

	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan error, 1)

	go func() {
		done <- server.Run(ctx)
	}()

	b.Cleanup(func() {
		cancel()

		select {
		case err := <-done:
			if err != nil {
				b.Errorf("server run: %v", err)
			}
		case <-time.After(10 * time.Second):
			b.Error("server shutdown timeout")
		}
	})

	deadline := time.Now().Add(5 * time.Second)

	for !server.IsRunning() {
		if time.Now().After(deadline) {
			b.Fatal("server startup timeout")
		}

		time.Sleep(time.Millisecond)
	}

	return server
}

func benchmarkRoundTrip(
	conn net.Conn,
	message *protocol.Message,
) error {
	if err := protocol.WriteMessage(conn, message); err != nil {
		return err
	}

	response, err := protocol.ReadMessage(conn)
	if err != nil {
		return err
	}

	if response.Header != message.Header {
		return fmt.Errorf("response header mismatch")
	}

	return nil
}

var roundTripPayloadSizes = []int{
	0,
	128,
	1024,
	16 * 1024,
	256 * 1024,
	1024 * 1024,
}

func BenchmarkUnixServer_RoundTrip(b *testing.B) {
	for _, size := range roundTripPayloadSizes {
		b.Run(fmt.Sprintf("%dB", size), func(b *testing.B) {
			server := startBenchmarkServer(b)

			conn, err := net.DialTimeout(
				"unix",
				server.SocketPath(),
				5*time.Second,
			)
			if err != nil {
				b.Fatal(err)
			}
			defer func() {
				_ = conn.Close()
			}()

			message, err := protocol.NewMessage(
				protocol.TypeRequest,
				1,
				make([]byte, size),
			)
			if err != nil {
				b.Fatal(err)
			}

			// Warmup
			if err := benchmarkRoundTrip(conn, message); err != nil {
				b.Fatal(err)
			}

			b.SetBytes(int64(message.Size()) * 2)
			b.ReportAllocs()

			for b.Loop() {
				if err := benchmarkRoundTrip(conn, message); err != nil {
					b.Fatal(err)
				}
			}
		})
	}
}

func BenchmarkUnixServer_ParallelRoundTrip(b *testing.B) {
	for _, size := range roundTripPayloadSizes {
		b.Run(fmt.Sprintf("%dB", size), func(b *testing.B) {
			server := startBenchmarkServer(b)

			message, err := protocol.NewMessage(
				protocol.TypeRequest,
				1,
				make([]byte, size),
			)
			if err != nil {
				b.Fatal(err)
			}

			b.SetBytes(int64(message.Size()) * 2)
			b.ReportAllocs()
			b.ResetTimer()

			b.RunParallel(func(pb *testing.PB) {
				conn, err := net.DialTimeout(
					"unix",
					server.SocketPath(),
					5*time.Second,
				)
				if err != nil {
					b.Error(err)
					return
				}
				defer func() {
					_ = conn.Close()
				}()

				for pb.Next() {
					if err := benchmarkRoundTrip(conn, message); err != nil {
						b.Error(err)
						return
					}
				}
			})

			b.StopTimer()
		})
	}
}
