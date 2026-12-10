package core_transport_request

import (
	"context"
	"errors"
	"sync/atomic"
	"testing"
)

func newBenchmarkManager(
	b *testing.B,
	limit int64,
) *Manager {
	b.Helper()

	m, err := NewManager(RequestConfig{
		MaxConcurrentRequests: limit,
		DefaultTimeout:        0,
	})
	if err != nil {
		b.Fatal(err)
	}

	return m
}

type handler struct{}

var benchmarkHandler handler

func (handler) Handle(
	_ context.Context,
	payload []byte,
) ([]byte, error) {
	return payload, nil
}

func BenchmarkManager_Execute(b *testing.B) {
	m := newBenchmarkManager(b, 1)
	ctx := context.Background()

	id := ID{
		ConnectionID: 1,
		RequestID:    1,
	}

	b.ReportAllocs()

	for b.Loop() {
		if _, err := m.Execute(
			ctx,
			id,
			nil,
			benchmarkHandler,
		); err != nil {
			b.Fatal(err)
		}
	}
}

func BenchmarkManager_ParallelExecute(b *testing.B) {
	m := newBenchmarkManager(b, 1024)
	ctx := context.Background()

	var nextConnectionID atomic.Uint64

	b.ReportAllocs()
	b.ResetTimer()

	b.RunParallel(func(pb *testing.PB) {
		id := ID{
			ConnectionID: nextConnectionID.Add(1),
			RequestID:    1,
		}

		for pb.Next() {
			if _, err := m.Execute(
				ctx,
				id,
				nil,
				benchmarkHandler,
			); err != nil {
				b.Error(err)
				return
			}
		}
	})
}

func BenchmarkManager_Overloaded(b *testing.B) {
	m := newBenchmarkManager(b, 1)
	ctx := context.Background()

	if !m.limiter.TryAcquire() {
		b.Fatal("failed to acquire slot")
	}
	defer m.limiter.Release()

	var nextConnectionID atomic.Uint64

	b.ReportAllocs()
	b.ResetTimer()

	b.RunParallel(func(pb *testing.PB) {
		id := ID{
			ConnectionID: nextConnectionID.Add(1),
			RequestID:    1,
		}

		for pb.Next() {
			_, err := m.Execute(
				ctx,
				id,
				nil,
				benchmarkHandler,
			)

			if !errors.Is(err, ErrOverloaded) {
				b.Errorf(
					"expected overload, got %v",
					err,
				)
				return
			}
		}
	})
}
