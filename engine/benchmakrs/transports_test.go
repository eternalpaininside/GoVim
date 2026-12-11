package benchmarks

import (
	"bytes"
	"fmt"
	"sync"
	"testing"
)

func BenchmarkGRPCUnix(b *testing.B) {
	runTransportBenchmark(
		b,
		NewGRPCUnix(),
	)
}

func BenchmarkGRPCTCP(b *testing.B) {
	runTransportBenchmark(
		b,
		NewGRPCTCP(),
	)
}

func BenchmarkMsgpack(b *testing.B) {
	runTransportBenchmark(
		b,
		NewMsgpack(),
	)
}

func BenchmarkHTTP(b *testing.B) {
	runTransportBenchmark(
		b,
		NewHTTP(),
	)
}

func BenchmarkHTTP2(b *testing.B) {
	runTransportBenchmark(
		b,
		NewHTTP2(),
	)
}

func BenchmarkHTTPS(b *testing.B) {
	runTransportBenchmark(
		b,
		NewHTTPS(),
	)
}

func BenchmarkWebSocket(b *testing.B) {
	runTransportBenchmark(
		b,
		NewWebSocket(),
	)
}

func BenchmarkGraphQL(b *testing.B) {
	runTransportBenchmark(
		b,
		NewGraphQL(),
	)
}

func TestTransports(t *testing.T) {
	transports := []Transport{
		NewRawUnix(),
		NewRawTCP(),
		NewGoVim(),
		NewGRPCUnix(),
		NewGRPCTCP(),
		NewMsgpack(),
		NewHTTP(),
		NewHTTP2(),
		NewHTTPS(),
		NewWebSocket(),
		NewGraphQL(),
	}

	for _, transport := range transports {
		t.Run(
			transport.Name(),
			func(t *testing.T) {
				for _, size := range payloadSizes {
					t.Run(
						fmt.Sprintf("Size=%d", size),
						func(t *testing.T) {
							testTransport(
								t,
								transport,
								size,
							)
						},
					)
				}
			},
		)
	}
}

func testTransport(
	t *testing.T,
	transport Transport,
	size int,
) {
	t.Helper()

	const clientsCount = 8

	server, err := transport.Start(
		Config{
			PayloadSize: size,
			Clients:     clientsCount,
		},
	)
	if err != nil {
		t.Fatal(err)
	}

	defer func() {
		if err := server.Close(); err != nil {
			t.Error(err)
		}
	}()

	clients := make(
		[]Client,
		0,
		clientsCount,
	)

	defer func() {
		for _, client := range clients {
			_ = client.Close()
		}
	}()

	for range clientsCount {
		client, err := server.Dial()
		if err != nil {
			t.Fatal(err)
		}

		clients = append(clients, client)
	}

	var wg sync.WaitGroup

	for id, client := range clients {
		wg.Go(func() {
			payload := make([]byte, size)

			for iteration := range 32 {
				for i := range payload {
					payload[i] = byte(
						(i + id + iteration) % 251,
					)
				}

				response, err := client.RoundTrip(
					payload,
				)
				if err != nil {
					t.Error(err)
					return
				}

				if !bytes.Equal(
					response,
					payload,
				) {
					t.Error(
						"invalid response payload",
					)
					return
				}
			}
		})
	}

	wg.Wait()
}
