package core_transport_request

import (
	"context"
	"sync"
	"testing"
)

func TestRegistry_ConcurrentLifecycle(t *testing.T) {
	const (
		workers    = 128
		iterations = 1000
		conns      = 8
	)

	registry := NewRegistry()

	var wg sync.WaitGroup
	ctx := context.Background()

	for i := range workers {
		wg.Go(func() {
			for j := range iterations {
				id := ID{
					ConnectionID: uint64(i%conns + 1),
					RequestID:    uint64(i*iterations + j + 1),
				}

				req := NewRequest(ctx, id, 0)

				if !registry.Register(req) {
					t.Error("registration failed")
					return
				}

				got, ok := registry.Get(id)
				if !ok || got != req {
					t.Error("unexpected request")
					return
				}

				if !registry.Remove(req) {
					t.Error("removal failed")
					return
				}
			}
		})
	}

	wg.Wait()

	if got := registry.Count(); got != 0 {
		t.Fatalf("remaining requests: %d", got)
	}

	if got := len(registry.conns); got != 0 {
		t.Fatalf("remaining connections: %d", got)
	}
}
