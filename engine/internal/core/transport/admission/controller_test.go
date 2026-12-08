package core_transport_admission

import (
	"runtime"
	"sync"
	"sync/atomic"
	"testing"
)

func TestController_ConcurrentAcquire(t *testing.T) {
	const (
		limit   = 128
		workers = 1024
	)

	c := NewController(limit)

	var wg sync.WaitGroup
	var acquired atomic.Int64

	start := make(chan struct{})

	for range workers {
		wg.Go(func() {
			<-start

			if c.TryAcquire() {
				acquired.Add(1)
			}
		})
	}

	close(start)
	wg.Wait()

	if got := acquired.Load(); got != limit {
		t.Fatalf("acquired: got %d, want %d", got, limit)
	}

	if got := c.Active(); got != limit {
		t.Fatalf("active: got %d, want %d", got, limit)
	}
}

func TestController_ConcurrentRelease(t *testing.T) {
	const limit = 1024

	c := NewController(limit)

	for range limit {
		if !c.TryAcquire() {
			t.Fatal("failed to acquire")
		}
	}

	var wg sync.WaitGroup

	for range limit {
		wg.Go(func() {
			c.Release()
		})
	}

	wg.Wait()

	if got := c.Active(); got != 0 {
		t.Fatalf("active: got %d, want 0", got)
	}
}

func TestController_ConcurrentAcquireRelease(t *testing.T) {
	const (
		limit      = 16
		workers    = 128
		iterations = 10_000
	)

	c := NewController(limit)

	var wg sync.WaitGroup
	var acquired atomic.Int64
	var released atomic.Int64
	var concurrent atomic.Int64

	start := make(chan struct{})

	for range workers {
		wg.Go(func() {
			<-start

			for range iterations {
				if !c.TryAcquire() {
					continue
				}

				acquired.Add(1)

				if n := concurrent.Add(1); n > limit {
					t.Errorf("limit exceeded: %d", n)
				}

				runtime.Gosched()

				concurrent.Add(-1)

				c.Release()
				released.Add(1)
			}
		})
	}

	close(start)
	wg.Wait()

	if acquired.Load() != released.Load() {
		t.Fatal("acquired and released mismatch")
	}

	if got := c.Active(); got != 0 {
		t.Fatalf("active: got %d, want 0", got)
	}
}
