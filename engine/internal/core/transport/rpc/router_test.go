package core_transport_rpc

import (
	"bytes"
	"context"
	"errors"
	"sync"
	"sync/atomic"
	"testing"
)

func TestRouter_Dispatch(t *testing.T) {
	router := NewRouter()
	ctx := context.Background()

	method := NewMethodID(1, 1)
	payload := []byte("ping")
	expected := []byte("pong")

	err := router.Register(method,
		func(ctx context.Context, data []byte) ([]byte, error) {
			if !bytes.Equal(data, payload) {
				t.Fatalf("unexpected payload: %s", data)
			}

			return expected, nil
		},
	)

	if err != nil {
		t.Fatal(err)
	}

	result, err := router.Dispatch(ctx, method, payload)
	if err != nil {
		t.Fatal(err)
	}

	if !bytes.Equal(result, expected) {
		t.Fatalf("unexpected response: %s", result)
	}

	_, err = router.Dispatch(ctx, NewMethodID(1, 2), nil)
	if !errors.Is(err, ErrMethodNotFound) {
		t.Fatalf("expected method not found, got %v", err)
	}

	ctx, cancel := context.WithCancel(ctx)
	cancel()

	_, err = router.Dispatch(ctx, method, nil)
	if !errors.Is(err, context.Canceled) {
		t.Fatalf("expected cancellation, got %v", err)
	}
}

func TestRouter_ConcurrentRegistration(t *testing.T) {
	const workers = 1024

	router := NewRouter()
	method := NewMethodID(1, 1)

	var wg sync.WaitGroup
	var registered atomic.Int64
	var rejected atomic.Int64

	start := make(chan struct{})

	handler := func(
		ctx context.Context,
		payload []byte,
	) ([]byte, error) {
		return nil, nil
	}

	for range workers {
		wg.Go(func() {
			<-start

			err := router.Register(method, handler)

			switch {
			case err == nil:
				registered.Add(1)

			case errors.Is(err, ErrMethodAlreadyRegistered):
				rejected.Add(1)

			default:
				t.Errorf("unexpected error: %v", err)
			}
		})
	}

	close(start)
	wg.Wait()

	if registered.Load() != 1 {
		t.Fatalf("registered: %d, expected 1", registered.Load())
	}

	if rejected.Load() != workers-1 {
		t.Fatalf("rejected: %d, expected %d",
			rejected.Load(), workers-1)
	}

	if router.Count() != 1 {
		t.Fatalf("unexpected router count: %d", router.Count())
	}
}

func TestRouter_ConcurrentDispatch(t *testing.T) {
	const (
		workers    = 128
		iterations = 1000
	)

	router := NewRouter()
	ctx := context.Background()

	var wg sync.WaitGroup
	var executed atomic.Int64

	start := make(chan struct{})

	for i := range workers {
		wg.Go(func() {
			<-start

			method := NewMethodID(1, uint16(i+1))
			expected := []byte{byte(i)}

			err := router.Register(method,
				func(ctx context.Context, payload []byte) ([]byte, error) {
					executed.Add(1)
					return expected, nil
				},
			)

			if err != nil {
				t.Error(err)
				return
			}

			for range iterations {
				result, err := router.Dispatch(ctx, method, nil)
				if err != nil {
					t.Error(err)
					return
				}

				if !bytes.Equal(result, expected) {
					t.Errorf("incorrect response for method %d", method)
					return
				}
			}
		})
	}

	close(start)
	wg.Wait()

	if router.Count() != workers {
		t.Fatalf("unexpected router count: %d", router.Count())
	}

	if executed.Load() != workers*iterations {
		t.Fatalf("unexpected execution count: %d", executed.Load())
	}
}

func TestRouter_HandlerError(t *testing.T) {
	router := NewRouter()
	method := NewMethodID(1, 1)

	expected := errors.New("handler failed")

	err := router.Register(method,
		func(ctx context.Context, payload []byte) ([]byte, error) {
			return nil, expected
		},
	)

	if err != nil {
		t.Fatal(err)
	}

	_, err = router.Dispatch(context.Background(), method, nil)

	if !errors.Is(err, expected) {
		t.Fatalf("unexpected error: %v", err)
	}
}
