package core_transport_request

import (
	"context"
	"sync"
	"sync/atomic"
	"testing"
)

func TestRequest_ConcurrentStart(t *testing.T) {
	const workers = 1024

	ctx := context.Background()
	req := NewRequest(ctx,
		ID{
			ConnectionID: 1,
			RequestID:    1,
		}, 0)

	var successful atomic.Int64
	var wg sync.WaitGroup

	start := make(chan struct{})

	for range workers {
		wg.Go(func() {
			<-start

			if req.TryTransition(StateRunning) {
				successful.Add(1)
			}
		})
	}

	close(start)
	wg.Wait()

	if got := successful.Load(); got != 1 {
		t.Fatalf("successful transitions: got %d, want 1", got)
	}

	if got := req.State(); got != StateRunning {
		t.Fatalf("state: got %s, want running", got)
	}
}

func TestRequest_ConcurrentCompletion(t *testing.T) {
	const workers = 1024

	ctx := context.Background()

	req := NewRequest(ctx,
		ID{
			ConnectionID: 1,
			RequestID:    1,
		}, 0)

	if !req.TryTransition(StateRunning) {
		t.Fatal("failed to start request")
	}

	states := [...]State{
		StateCompleted,
		StateFailed,
		StateCancelled,
		StateTimedOut,
	}

	var successful atomic.Int64
	var winner atomic.Uint32
	var wg sync.WaitGroup

	start := make(chan struct{})

	for i := range workers {
		next := states[i%len(states)]

		wg.Go(func() {
			<-start

			if req.TryTransition(next) {
				winner.Store(uint32(next))
				successful.Add(1)
			}
		})
	}

	close(start)
	wg.Wait()

	if got := successful.Load(); got != 1 {
		t.Fatalf("successful transitions: got %d, want 1", got)
	}

	if got := req.State(); got != State(winner.Load()) {
		t.Fatalf("unexpected final state: %s", got)
	}

	if !req.IsTerminal() {
		t.Fatal("request is not terminal")
	}
}

func TestRequest_ConcurrentLifecycle(t *testing.T) {
	const (
		iterations = 100
		workers    = 128
	)

	states := [...]State{
		StateQueued,
		StateRunning,
		StateCompleted,
		StateFailed,
		StateCancelled,
		StateTimedOut,
		StateRejected,
	}

	ctx := context.Background()
	for i := range iterations {
		req := NewRequest(ctx,
			ID{
				ConnectionID: 1,
				RequestID:    uint64(i + 1),
			}, 0)

		var terminalTransitions atomic.Int64
		var wg sync.WaitGroup

		start := make(chan struct{})

		for j := range workers {
			next := states[j%len(states)]

			wg.Go(func() {
				<-start

				if req.TryTransition(next) &&
					next.IsTerminal() {
					terminalTransitions.Add(1)
				}
			})
		}

		close(start)
		wg.Wait()

		if got := terminalTransitions.Load(); got != 1 {
			t.Fatalf(
				"iteration %d: terminal transitions: got %d, want 1",
				i, got,
			)
		}

		if !req.IsTerminal() {
			t.Fatalf(
				"iteration %d: non-terminal state: %s",
				i, req.State(),
			)
		}
	}
}
