package core_transport_admission

import (
	"fmt"
	"testing"
)

func BenchmarkController_AcquireRelease(b *testing.B) {
	for _, parallelism := range []int{1, 2, 4, 8} {
		b.Run(
			fmt.Sprintf("Parallelism=%d", parallelism),
			func(b *testing.B) {
				c := NewController(128)

				b.SetParallelism(parallelism)
				b.ReportAllocs()
				b.ResetTimer()

				b.RunParallel(func(pb *testing.PB) {
					for pb.Next() {
						if !c.TryAcquire() {
							b.Error("unexpected rejection")
							continue
						}

						c.Release()
					}
				})
			},
		)
	}
}

func BenchmarkController_RejectedAcquire(b *testing.B) {
	c := NewController(1)

	if !c.TryAcquire() {
		b.Fatal("failed to acquire")
	}

	b.ReportAllocs()
	b.ResetTimer()

	b.RunParallel(func(pb *testing.PB) {
		for pb.Next() {
			if c.TryAcquire() {
				b.Error("unexpected acquire")
			}
		}
	})
}
