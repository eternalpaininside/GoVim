package core_transport_request

import (
	"time"

	core_metrics "github.com/eternalpaininside/GoVim/engine/internal/core/metrics"
)

type Metrics struct {
	received   core_metrics.Counter
	started    core_metrics.Counter
	completed  core_metrics.Counter
	failed     core_metrics.Counter
	cancelled  core_metrics.Counter
	timedOut   core_metrics.Counter
	rejected   core_metrics.Counter
	duplicates core_metrics.Counter
	overloaded core_metrics.Counter

	active core_metrics.Gauge
	peak   core_metrics.PeakGauge

	totalExecutionTime core_metrics.Counter
}

func (rm *Metrics) OnStarted() {
	rm.started.Inc()

	active := rm.active.Inc()
	rm.peak.Observe(uint64(active))
}

func (rm *Metrics) OnReceived() {
	rm.received.Inc()
}

func (rm *Metrics) OnDuplicate() {
	rm.duplicates.Inc()
}

func (rm *Metrics) OnOverloaded() {
	rm.overloaded.Inc()
}

func (rm *Metrics) OnFinished(
	state State,
	duration time.Duration,
	started bool,
) {
	switch state {
	case StateCompleted:
		rm.completed.Inc()
	case StateFailed:
		rm.failed.Inc()
	case StateCancelled:
		rm.cancelled.Inc()
	case StateTimedOut:
		rm.timedOut.Inc()
	case StateRejected:
		rm.rejected.Inc()
	}

	if started {
		rm.totalExecutionTime.Add(
			uint64(duration),
		)
		rm.active.Dec()
	}
}

type MetricsSnapshot struct {
	Received   uint64
	Started    uint64
	Completed  uint64
	Failed     uint64
	Cancelled  uint64
	TimedOut   uint64
	Rejected   uint64
	Duplicates uint64
	Overloaded uint64

	Active int64
	Peak   int64

	TotalExecutionTime time.Duration
}

func (rm *Metrics) Snapshot() MetricsSnapshot {
	return MetricsSnapshot{
		Received:   rm.received.Value(),
		Started:    rm.started.Value(),
		Completed:  rm.completed.Value(),
		Failed:     rm.failed.Value(),
		Cancelled:  rm.cancelled.Value(),
		TimedOut:   rm.timedOut.Value(),
		Rejected:   rm.rejected.Value(),
		Duplicates: rm.duplicates.Value(),
		Overloaded: rm.overloaded.Value(),

		Active: rm.active.Value(),
		Peak:   int64(rm.peak.Value()),

		TotalExecutionTime: time.Duration(
			rm.totalExecutionTime.Value(),
		),
	}
}
