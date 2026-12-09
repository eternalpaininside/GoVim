package core_transport_request

import (
	"context"
	"testing"
)

func BenchmarkRequest_Lifecycle(b *testing.B) {
	b.ReportAllocs()

	for b.Loop() {
		ctx := context.Background()
		req := NewRequest(ctx,
			ID{
				ConnectionID: 1,
				RequestID:    1,
			}, 0)

		req.TryTransition(StateQueued)
		req.TryTransition(StateRunning)
		req.TryTransition(StateCompleted)
	}
}

func BenchmarkRequest_ParallelLifecycle(b *testing.B) {
	b.ReportAllocs()

	b.RunParallel(func(pb *testing.PB) {
		ctx := context.Background()
		for pb.Next() {
			req := NewRequest(ctx,
				ID{
					ConnectionID: 1,
					RequestID:    1,
				}, 0)

			req.TryTransition(StateQueued)
			req.TryTransition(StateRunning)
			req.TryTransition(StateCompleted)
		}
	})
}

func BenchmarkRequest_RejectedTransition(b *testing.B) {
	ctx := context.Background()
	req := NewRequest(ctx, ID{
		ConnectionID: 1,
		RequestID:    1,
	}, 0)

	req.TryTransition(StateRunning)
	req.TryTransition(StateCompleted)

	b.ReportAllocs()
	b.ResetTimer()

	b.RunParallel(func(pb *testing.PB) {
		for pb.Next() {
			req.TryTransition(StateCancelled)
		}
	})
}
