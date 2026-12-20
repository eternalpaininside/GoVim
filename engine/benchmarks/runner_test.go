package benchmarks

import (
	"bytes"
	"fmt"
	"sync"
	"testing"
)

func runTransportBenchmark(
	b *testing.B,
	transport Transport,
) {
	b.Helper()

	for _, config := range configurations() {
		name := fmt.Sprintf(
			"Size=%d/Clients=%d",
			config.PayloadSize,
			config.Clients,
		)

		b.Run(name, func(b *testing.B) {
			runRoundTrip(b, transport, config)
		})
	}
}

func runRoundTrip(
	b *testing.B,
	transport Transport,
	config Config,
) {
	b.Helper()
	b.StopTimer()

	server, err := transport.Start(config)
	if err != nil {
		b.Fatal(err)
	}

	defer func() {
		_ = server.Close()
	}()

	payload := make([]byte, config.PayloadSize)

	for i := range payload {
		payload[i] = byte(i % 251)
	}

	clients := make([]Client, 0, config.Clients)

	defer func() {
		for _, client := range clients {
			_ = client.Close()
		}
	}()

	for range config.Clients {
		client, err := server.Dial()
		if err != nil {
			b.Fatal(err)
		}

		clients = append(clients, client)
	}

	// Проверка корректности и прогрев соединений.
	for _, client := range clients {
		response, err := client.RoundTrip(payload)
		if err != nil {
			b.Fatal(err)
		}

		if !bytes.Equal(response, payload) {
			b.Fatal("invalid warmup response")
		}
	}

	var wg sync.WaitGroup

	start := make(chan struct{})
	errors := make(chan error, config.Clients)

	for i, client := range clients {
		iterations := b.N / config.Clients

		if i < b.N%config.Clients {
			iterations++
		}

		wg.Go(func() {
			<-start

			for range iterations {
				response, err := client.RoundTrip(payload)
				if err != nil {
					errors <- err
					return
				}

				if len(response) != len(payload) {
					errors <- fmt.Errorf(
						"invalid response size: %d",
						len(response),
					)
					return
				}
			}
		})
	}

	b.ReportAllocs()
	b.SetBytes(int64(config.PayloadSize) * 2)

	b.ResetTimer()
	b.StartTimer()

	close(start)
	wg.Wait()

	b.StopTimer()

	close(errors)

	for err := range errors {
		b.Error(err)
	}
}
