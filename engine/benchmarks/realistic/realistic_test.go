package realistic

import (
	"flag"
	"testing"
	"time"
)

var realisticDuration = flag.Duration(
	"realistic-duration",
	10*time.Second,
	"duration of a realistic workload run",
)

func BenchmarkGoVimRealistic(b *testing.B) {
	scenarios := []struct {
		name string
		mode WorkloadMode
	}{
		{"RPC", WorkloadRPC},
		{"Events", WorkloadEvents},
		{"Broadcast", WorkloadBroadcast},
		{"Cancellation", WorkloadCancellation},
		{"Mixed", WorkloadMixed},
	}

	for _, scenario := range scenarios {
		b.Run(scenario.name, func(b *testing.B) {
			benchmarkWorkload(b, scenario.mode)
		})
	}
}

func benchmarkWorkload(
	b *testing.B,
	mode WorkloadMode,
) {
	config := DefaultWorkloadConfig()

	runner, err := NewRunner(config)
	if err != nil {
		b.Fatal(err)
	}

	for i := 0; i < b.N; i++ {
		result, err := runner.RunMode(
			b.Context(),
			*realisticDuration,
			mode,
		)
		if err != nil {
			b.Fatal(err)
		}

		reportResult(b, result)

		if mode.HasEvents() {
			reportEventMetrics(b, result)

			delivery := result.Delivery

			if delivery.Duplicates != 0 {
				b.Fatalf(
					"duplicate events: %d",
					delivery.Duplicates,
				)
			}

			if delivery.Unknown != 0 {
				b.Fatalf(
					"unknown events: %d",
					delivery.Unknown,
				)
			}
		}

		if result.Metrics.Failed != 0 {
			b.Fatalf(
				"failed requests: %d",
				result.Metrics.Failed,
			)
		}

		if mode == WorkloadEvents &&
			result.Events.Received == 0 {
			b.Fatal("no received events")
		}
	}
}

func reportResult(b *testing.B, result RunResult) {
	b.Helper()

	m := result.Metrics

	b.ReportMetric(0, "ns/op")

	b.ReportMetric(result.RPS(), "req/s")

	b.ReportMetric(
		result.Throughput()/1e6,
		"MB/s",
	)

	b.ReportMetric(
		result.SuccessRate(),
		"success%",
	)

	b.ReportMetric(
		float64(result.Phases),
		"phases",
	)

	b.ReportMetric(float64(m.Requests), "requests")
	b.ReportMetric(float64(m.Rejected), "rejected")
	b.ReportMetric(float64(m.Cancelled), "cancelled")
	b.ReportMetric(float64(m.Failed), "failed")

	b.ReportMetric(
		float64(m.AverageLatency.Nanoseconds())/1000,
		"avg-us",
	)

	b.ReportMetric(
		float64(m.P50.Nanoseconds())/1000,
		"p50-us",
	)

	b.ReportMetric(
		float64(m.P95.Nanoseconds())/1000,
		"p95-us",
	)

	b.ReportMetric(
		float64(m.P99.Nanoseconds())/1000,
		"p99-us",
	)

	b.ReportMetric(
		float64(m.P999.Nanoseconds())/1000,
		"p999-us",
	)

	b.ReportMetric(
		float64(m.MaxLatency.Nanoseconds())/1000,
		"max-us",
	)
}

func reportEventMetrics(
	b *testing.B,
	result RunResult,
) {
	b.Helper()

	events := result.Events

	b.ReportMetric(result.EPS(), "events/s")
	b.ReportMetric(
		result.EventThroughput()/1e6,
		"event-MB/s",
	)

	b.ReportMetric(float64(events.Attempted), "events-attempted")
	b.ReportMetric(float64(events.Sent), "events-sent")
	b.ReportMetric(float64(events.Received), "events-received")
	b.ReportMetric(float64(events.Failed), "events-failed")

	b.ReportMetric(
		float64(events.AverageLatency)/1e3,
		"event-avg-us",
	)
	b.ReportMetric(
		float64(events.MaxLatency)/1e3,
		"event-max-us",
	)

	b.ReportMetric(float64(events.P50)/1e3, "event-p50-us")
	b.ReportMetric(float64(events.P95)/1e3, "event-p95-us")
	b.ReportMetric(float64(events.P99)/1e3, "event-p99-us")
	b.ReportMetric(float64(events.P999)/1e3, "event-p999-us")
	delivery := result.Delivery

	b.ReportMetric(
		float64(delivery.Missing),
		"events-missing",
	)

	b.ReportMetric(
		float64(delivery.Duplicates),
		"events-duplicates",
	)

	b.ReportMetric(
		float64(delivery.Unknown),
		"events-unknown",
	)

	b.ReportMetric(
		result.EventSendRate(),
		"event-sends/s",
	)

	b.ReportMetric(
		result.EventFanout(),
		"event-fanout",
	)
	if result.Metrics.Requests > 0 {
		b.ReportMetric(
			float64(result.Metrics.Cancelled)/
				float64(result.Metrics.Requests)*100,
			"cancelled%",
		)
	}

	if result.Duration > 0 {
		b.ReportMetric(
			float64(result.Metrics.Cancelled)/
				result.Duration.Seconds(),
			"cancelled/s",
		)
	}
}
