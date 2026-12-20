package core_transport_unix

import (
	"fmt"
	"net"
	"os"
	"path/filepath"
	"sync"
	"testing"
	"time"

	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
)

func BenchmarkProtocolUnix_RoundTrip(b *testing.B) {
	for _, size := range []int{
		64, 1024, 4096, 65536,
	} {
		for _, clients := range []int{
			1, 2, 4, 8, 16, 32,
		} {
			b.Run(
				fmt.Sprintf(
					"Payload=%d/Clients=%d",
					size,
					clients,
				),
				func(b *testing.B) {
					benchmarkProtocolUnixRoundTrip(
						b, size, clients,
					)
				},
			)
		}
	}
}

func benchmarkProtocolUnixRoundTrip(
	b *testing.B,
	size, clients int,
) {
	dir, err := os.MkdirTemp("/tmp", "gv-bench-")
	if err != nil {
		b.Fatal(err)
	}
	defer func() {
		_ = os.RemoveAll(dir)
	}()

	path := filepath.Join(dir, "bench.sock")

	listener, err := net.Listen("unix", path)
	if err != nil {
		b.Fatal(err)
	}
	defer func() {
		_ = listener.Close()
	}()

	var serverWG sync.WaitGroup

	connections := make([]net.Conn, 0, clients)

	defer func() {
		for _, conn := range connections {
			_ = conn.Close()
		}

		serverWG.Wait()
	}()

	// Подготовка соединений и серверных обработчиков.
	for range clients {
		client, err := net.DialTimeout(
			"unix",
			path,
			5*time.Second,
		)
		if err != nil {
			b.Fatal(err)
		}

		connections = append(connections, client)

		server, err := listener.Accept()
		if err != nil {
			b.Fatal(err)
		}

		reader := protocol.NewReader(server)
		writer := protocol.NewWriter(server)

		serverWG.Go(func() {
			defer func() {
				_ = server.Close()
			}()

			var message protocol.Message

			for {
				if err := reader.ReadMessageInto(
					&message,
				); err != nil {
					return
				}

				if err := writer.WriteMessage(
					&message,
				); err != nil {
					return
				}
			}
		})
	}

	// Подготовка сообщений для каждого клиента.
	messages := make([]*protocol.Message, clients)

	for i := range clients {
		message, err := protocol.NewMessage(
			protocol.TypeRequest,
			1,
			make([]byte, size),
		)
		if err != nil {
			b.Fatal(err)
		}

		messages[i] = message
	}

	var clientWG sync.WaitGroup

	readers := make([]*protocol.ProtocolReader, 0, clients)
	writers := make([]*protocol.ProtocolWriter, 0, clients)
	for _, conn := range connections {
		readers = append(readers, protocol.NewReader(conn))
		writers = append(writers, protocol.NewWriter(conn))
	}

	errs := make(chan error, clients)

	b.ReportAllocs()
	b.SetBytes(int64(size) * 2)
	b.ResetTimer()

	// Измеряемый участок.
	for i := range connections {
		iterations := b.N / clients

		if i < b.N%clients {
			iterations++
		}

		clientWG.Go(func() {
			reader := readers[i]
			writer := writers[i]

			request := messages[i]
			var response protocol.Message

			for range iterations {
				if err := writer.WriteMessage(
					request,
				); err != nil {
					errs <- err
					return
				}

				if err := reader.ReadMessageInto(
					&response,
				); err != nil {
					errs <- err
					return
				}
			}
		})
	}

	clientWG.Wait()
	b.StopTimer()

	close(errs)

	for err := range errs {
		b.Fatal(err)
	}
}
