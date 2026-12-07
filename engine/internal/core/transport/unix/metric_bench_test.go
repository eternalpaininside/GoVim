package core_transport_unix

import "testing"

func BenchmarkMetrics_Snapshot(b *testing.B) {
	var m Metrics

	m.OnServerStarted()
	m.OnConnectionAccepted()
	m.OnMessageReceived(1024)
	m.OnMessageSent(1024)

	b.ReportAllocs()

	for b.Loop() {
		_ = m.Snapshot()
	}
}

func BenchmarkMetrics_Traffic(b *testing.B) {
	var m Metrics

	b.ReportAllocs()

	b.RunParallel(func(pb *testing.PB) {
		for pb.Next() {
			m.OnMessageReceived(1024)
			m.OnMessageSent(1024)
		}
	})
}
