package core_transport_unix

import (
	"fmt"
	"io"
	"net"
	"os"
	"path/filepath"
	"sync"
	"testing"
	"time"
)

// INFO: 32 clients and 2 CPU take max profit
// 343K RoundTrip/sec, 1.444x upper than 1 CPU
// Best paylod size - 4KiB, ns/op 2913,9.
func BenchmarkRawUnix_RoundTrip(b *testing.B) {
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
					benchmarkRawUnix(b, size, clients)
				},
			)
		}
	}
}

func benchmarkRawUnix(
	b *testing.B,
	size, clients int,
) {
	dir, err := os.MkdirTemp(
		"/tmp",
		"gv-bench-",
	)
	if err != nil {
		b.Fatal(err)
	}
	defer func() {
		_ = os.RemoveAll(dir)
	}()

	path := filepath.Join(
		dir,
		"bench.sock",
	)

	listener, err := net.Listen(
		"unix",
		path,
	)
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

		serverWG.Go(func() {
			defer func() {
				_ = server.Close()
			}()

			buffer := make([]byte, size)

			for {
				_, err := io.ReadFull(server, buffer)
				if err != nil {
					return
				}

				if err := rawBenchWriteFull(
					server, buffer,
				); err != nil {
					return
				}
			}
		})
	}

	requests := make([][]byte, clients)
	responses := make([][]byte, clients)

	for i := range clients {
		requests[i] = make([]byte, size)
		responses[i] = make([]byte, size)
	}

	var clientWG sync.WaitGroup

	errs := make(chan error, clients)

	b.ReportAllocs()
	b.SetBytes(int64(size) * 2)
	b.ResetTimer()

	for i, conn := range connections {
		iterations := b.N / clients

		if i < b.N%clients {
			iterations++
		}

		clientWG.Go(func() {
			for range iterations {
				if err := rawBenchWriteFull(
					conn,
					requests[i],
				); err != nil {
					errs <- err
					return
				}

				if _, err := io.ReadFull(
					conn,
					responses[i],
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

func rawBenchWriteFull(
	w io.Writer,
	data []byte,
) error {
	for len(data) > 0 {
		n, err := w.Write(data)
		if err != nil {
			return err
		}

		if n <= 0 || n > len(data) {
			return io.ErrShortWrite
		}

		data = data[n:]
	}

	return nil
}
