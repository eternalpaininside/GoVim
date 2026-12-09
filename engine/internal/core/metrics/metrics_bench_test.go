package core_metrics

import "testing"

func BenchmarkCounter_Inc(b *testing.B) {
	var c Counter

	b.ReportAllocs()

	for b.Loop() {
		c.Inc()
	}
}

func BenchmarkCounter_Parallel(b *testing.B) {
	var c Counter

	b.ReportAllocs()

	b.RunParallel(func(pb *testing.PB) {
		for pb.Next() {
			c.Inc()
		}
	})
}

func BenchmarkGauge_Parallel(b *testing.B) {
	var g Gauge

	b.ReportAllocs()

	b.RunParallel(func(pb *testing.PB) {
		for pb.Next() {
			g.Inc()
			g.Dec()
		}
	})
}

func BenchmarkPeakGauge_Observe(b *testing.B) {
	b.Run("FastPath", func(b *testing.B) {
		var p PeakGauge
		p.Observe(1000)

		b.ReportAllocs()

		for b.Loop() {
			p.Observe(500)
		}
	})

	b.Run("Update", func(b *testing.B) {
		var p PeakGauge
		var value uint64

		b.ReportAllocs()

		for b.Loop() {
			value++
			p.Observe(value)
		}
	})
}


