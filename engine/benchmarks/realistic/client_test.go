package realistic

import (
	"bytes"
	"context"
	"fmt"
	"sync"
	"testing"
	"time"

	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
)

func startTestClient(t *testing.T) *Client {
	t.Helper()

	server, err := StartServer(
		t.Context(),
		DefaultWorkloadConfig(),
	)
	if err != nil {
		t.Fatal(err)
	}

	t.Cleanup(func() {
		if err := server.Close(); err != nil {
			t.Error(err)
		}
	})

	ctx, cancel := context.WithTimeout(
		t.Context(),
		5*time.Second,
	)
	defer cancel()

	client, err := DialClient(ctx, server.SocketPath())
	if err != nil {
		t.Fatal(err)
	}

	t.Cleanup(func() {
		if err := client.Close(); err != nil {
			t.Error(err)
		}
	})

	return client
}

func assertResult(
	t *testing.T,
	result requestResult,
	err error,
	expected []byte,
) {
	t.Helper()

	if err != nil {
		t.Fatal(err)
	}

	if result.status != rpc.StatusOK {
		t.Fatalf("unexpected status: %v", result.status)
	}

	if !bytes.Equal(result.payload, expected) {
		t.Fatal("response payload mismatch")
	}
}

func TestClient_Call(t *testing.T) {
	client := startTestClient(t)

	ctx, cancel := context.WithTimeout(
		t.Context(),
		5*time.Second,
	)
	defer cancel()

	payload := []byte("hello govim")

	result, err := client.Call(
		ctx,
		EchoMethod,
		payload,
	)

	assertResult(t, result, err, payload)
}

func TestClient_ConcurrentCalls(t *testing.T) {
	client := startTestClient(t)

	ctx, cancel := context.WithTimeout(
		t.Context(),
		5*time.Second,
	)
	defer cancel()

	const (
		workers = 16
		calls   = 128
	)

	var wg sync.WaitGroup

	for worker := range workers {
		wg.Go(func() {
			for i := range calls {
				payload := fmt.Appendf(
					nil,
					"worker=%d request=%d",
					worker,
					i,
				)

				result, err := client.Call(
					ctx,
					EchoMethod,
					payload,
				)
				if err != nil {
					t.Error(err)
					return
				}

				if result.status != rpc.StatusOK {
					t.Errorf(
						"unexpected status: %v",
						result.status,
					)
					return
				}

				if !bytes.Equal(result.payload, payload) {
					t.Error("response payload mismatch")
					return
				}
			}
		})
	}

	wg.Wait()

	if count := client.pending.count(); count != 0 {
		t.Fatalf("pending requests leaked: %d", count)
	}
}

func TestClient_OutOfOrderResponses(t *testing.T) {
	client := startTestClient(t)

	ctx, cancel := context.WithTimeout(
		t.Context(),
		5*time.Second,
	)
	defer cancel()

	type completedCall struct {
		name   string
		result requestResult
		err    error
	}

	completed := make(chan completedCall, 2)

	go func() {
		result, err := client.Call(
			ctx,
			DelayedEchoMethod,
			[]byte("slow"),
		)

		completed <- completedCall{
			name:   "slow",
			result: result,
			err:    err,
		}
	}()

	for client.pending.count() == 0 {
		select {
		case <-ctx.Done():
			t.Fatal(ctx.Err())
		case <-time.After(time.Millisecond):
		}
	}

	go func() {
		result, err := client.Call(
			ctx,
			EchoMethod,
			[]byte("fast"),
		)

		completed <- completedCall{
			name:   "fast",
			result: result,
			err:    err,
		}
	}()

	first := <-completed
	second := <-completed

	assertResult(
		t,
		first.result,
		first.err,
		[]byte(first.name),
	)

	assertResult(
		t,
		second.result,
		second.err,
		[]byte(second.name),
	)

	if first.name != "fast" {
		t.Fatalf(
			"expected fast response first, got %s",
			first.name,
		)
	}
}

func TestClient_CloseWithPending(t *testing.T) {
	client := startTestClient(t)

	ctx, cancel := context.WithTimeout(
		t.Context(),
		5*time.Second,
	)
	defer cancel()

	result := make(chan error, 1)

	go func() {
		_, err := client.Call(
			ctx,
			DelayedEchoMethod,
			[]byte("pending"),
		)

		result <- err
	}()

	for client.pending.count() == 0 {
		select {
		case <-ctx.Done():
			t.Fatal(ctx.Err())
		case <-time.After(time.Millisecond):
		}
	}

	if err := client.Close(); err != nil {
		t.Fatal(err)
	}

	select {
	case err := <-result:
		if err == nil {
			t.Fatal("expected connection error")
		}

	case <-ctx.Done():
		t.Fatal("pending request was not completed")
	}

	if count := client.pending.count(); count != 0 {
		t.Fatalf("pending requests leaked: %d", count)
	}
}

func TestClient_VariablePayload(t *testing.T) {
	client := startTestClient(t)

	ctx, cancel := context.WithTimeout(
		t.Context(),
		10*time.Second,
	)
	defer cancel()

	generator := NewPayloadGenerator(DefaultSeed)

	buffer := make([]byte, MaxPayloadSize)

	for i := range 256 {
		payload := buffer[:generator.NextSize()]

		for j := range payload {
			payload[j] = byte((i + j) % 251)
		}

		result, err := client.Call(
			ctx,
			EchoMethod,
			payload,
		)

		assertResult(t, result, err, payload)
	}
}
