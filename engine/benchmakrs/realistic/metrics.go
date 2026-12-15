package realistic

import (
	"context"
	"errors"
	"sync/atomic"
	"time"

	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
)

type Metrics struct {
	requests   atomic.Uint64
	successful atomic.Uint64
	rejected   atomic.Uint64
	cancelled  atomic.Uint64
	failed     atomic.Uint64

	bytesSent     atomic.Uint64
	bytesReceived atomic.Uint64

	totalLatency atomic.Uint64
	maxLatency   atomic.Uint64

	histogram LatencyHistogram
}

type MetricsSnapshot struct {
	Requests   uint64
	Successful uint64
	Rejected   uint64
	Cancelled  uint64
	Failed     uint64

	BytesSent     uint64
	BytesReceived uint64

	AverageLatency time.Duration
	MaxLatency     time.Duration

	P50  time.Duration
	P95  time.Duration
	P99  time.Duration
	P999 time.Duration
}

func (m *Metrics) Record(
	result requestResult,
	err error,
	payloadSize int,
) {
	switch {
	case errors.Is(err, context.Canceled),
		errors.Is(err, context.DeadlineExceeded):

		m.cancelled.Add(1)

	case err != nil:
		m.failed.Add(1)

	default:
		m.bytesSent.Add(uint64(payloadSize))
		m.bytesReceived.Add(uint64(len(result.payload)))

		switch result.status {
		case rpc.StatusOK:
			m.successful.Add(1)
			m.recordLatency(result.latency)

		case rpc.StatusOverloaded:
			m.rejected.Add(1)

		default:
			m.failed.Add(1)
		}
	}

	m.requests.Add(1)
}

func (m *Metrics) recordLatency(
	latency time.Duration,
) {
	value := uint64(latency)

	m.totalLatency.Add(value)
	m.histogram.Record(latency)

	for {
		current := m.maxLatency.Load()

		if value <= current {
			return
		}

		if m.maxLatency.CompareAndSwap(
			current,
			value,
		) {
			return
		}
	}
}

func (m *Metrics) Snapshot() MetricsSnapshot {
	successful := m.successful.Load()

	var average time.Duration

	if successful > 0 {
		average = time.Duration(
			m.totalLatency.Load() / successful,
		)
	}

	return MetricsSnapshot{
		Requests:   m.requests.Load(),
		Successful: successful,
		Rejected:   m.rejected.Load(),
		Cancelled:  m.cancelled.Load(),
		Failed:     m.failed.Load(),

		BytesSent:     m.bytesSent.Load(),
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
