package realistic

import (
	"sync/atomic"
	"time"
)

type EventMetrics struct {
	attempted atomic.Uint64
	sent      atomic.Uint64
	received  atomic.Uint64
	failed    atomic.Uint64

	bytesReceived atomic.Uint64

	totalLatency atomic.Uint64
	maxLatency   atomic.Uint64

	histogram LatencyHistogram
}

type EventMetricsSnapshot struct {
	Attempted uint64
	Sent      uint64
	Received  uint64
	Failed    uint64

	BytesReceived uint64

	AverageLatency time.Duration
	MaxLatency     time.Duration

	P50  time.Duration
	P95  time.Duration
	P99  time.Duration
	P999 time.Duration
}

func (m *EventMetrics) RecordAttempt() {
	m.attempted.Add(1)
}

func (m *EventMetrics) RecordSend(err error) {
	if err != nil {
		m.failed.Add(1)
		return
	}

	m.sent.Add(1)
}

func (m *EventMetrics) RecordReceive(
	size int,
	latency time.Duration,
) {
	if latency < 0 {
		latency = 0
	}

	value := uint64(latency)

	m.bytesReceived.Add(uint64(size))
	m.totalLatency.Add(value)
	m.histogram.Record(latency)

	for {
		current := m.maxLatency.Load()

		if value <= current {
			break
		}

		if m.maxLatency.CompareAndSwap(
			current,
			value,
		) {
			break
		}
	}

	m.received.Add(1)
}

func (m *EventMetrics) Snapshot() EventMetricsSnapshot {
	received := m.received.Load()

	var average time.Duration

	if received > 0 {
		average = time.Duration(
			m.totalLatency.Load() / received,
		)
	}

	return EventMetricsSnapshot{
		Attempted: m.attempted.Load(),
		Sent:      m.sent.Load(),
		Received:  received,
		Failed:    m.failed.Load(),

		BytesReceived: m.bytesReceived.Load(),

		AverageLatency: average,
		MaxLatency: time.Duration(
			m.maxLatency.Load(),
		),

		P50:  m.histogram.Percentile(50),
		P95:  m.histogram.Percentile(95),
		P99:  m.histogram.Percentile(99),
		P999: m.histogram.Percentile(99.9),
	}
}
