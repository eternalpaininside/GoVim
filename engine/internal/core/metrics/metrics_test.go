package core_metrics

import (
	"sync"
	"testing"
)

func TestCounter(t *testing.T) {
	var c Counter

	c.Inc()
	c.Add(10)
	c.Add(0)

	if got := c.Value(); got != 11 {
		t.Fatalf("expected 11, got %d", got)
	}
}

func TestCounterConcurrent(t *testing.T) {
	var c Counter
	var wg sync.WaitGroup

	const workers = 100
	const iterations = 1000

	for range workers {
		wg.Go(func() {
			for range iterations {
				c.Inc()
			}
		})
	}

	wg.Wait()

	if got := c.Value(); got != workers*iterations {
		t.Fatalf(
			"expected %d, got %d",
			workers*iterations,
			got,
		)
	}
}

func TestGauge(t *testing.T) {
	var g Gauge

	if got := g.Inc(); got != 1 {
		t.Fatalf("expected 1, got %d", got)
	}

	if got := g.Add(10); got != 11 {
		t.Fatalf("expected 11, got %d", got)
	}

	if got := g.Dec(); got != 10 {
		t.Fatalf("expected 10, got %d", got)
	}

	if got := g.Sub(15); got != -5 {
		t.Fatalf("expected -5, got %d", got)
	}

	g.Set(100)

	if got := g.Value(); got != 100 {
		t.Fatalf("expected 100, got %d", got)
	}
}

func TestGaugeConcurrent(t *testing.T) {
	var g Gauge
	var wg sync.WaitGroup

	const workers = 100
	const iterations = 1000

	for range workers {
		wg.Go(func() {
			for range iterations {
				g.Inc()
			}
		})

		wg.Go(func() {
			for range iterations {
				g.Dec()
			}
		})
	}

	wg.Wait()

	if got := g.Value(); got != 0 {
		t.Fatalf("expected 0, got %d", got)
	}
}

func TestPeakGauge(t *testing.T) {
	var p PeakGauge

	p.Observe(10)
	p.Observe(5)
	p.Observe(20)
	p.Observe(15)

	if got := p.Value(); got != 20 {
		t.Fatalf("expected 20, got %d", got)
	}
}

func TestPeakGaugeConcurrent(t *testing.T) {
	var p PeakGauge
	var wg sync.WaitGroup

	const workers = 1000

	for i := range workers {
		wg.Go(func() {
			p.Observe(uint64(i + 1))
		})
	}

	wg.Wait()

	if got := p.Value(); got != workers {
		t.Fatalf(
			"expected %d, got %d",
			workers,
			got,
		)
	}
}
