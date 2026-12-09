package core_transport_unix

import (
	"sync/atomic"
	"time"

	core_metrics "github.com/eternalpaininside/GoVim/engine/internal/core/metrics"
)

const UptimeNotStarted = time.Duration(-1)

type Metrics struct {
	acceptedConns core_metrics.Counter
	rejectedConns core_metrics.Counter
	closedConns   core_metrics.Counter
	activeConns   core_metrics.Gauge
	peakConns     core_metrics.PeakGauge

	messagesReceived core_metrics.Counter
	messagesSent     core_metrics.Counter

	bytesReceived core_metrics.Counter
	bytesSent     core_metrics.Counter

	readErrors    core_metrics.Counter
	writeErrors   core_metrics.Counter
	handlerErrors core_metrics.Counter
	acceptErrors  core_metrics.Counter

	startedAt atomic.Pointer[time.Time]
}

func (m *Metrics) OnServerStarted() {
	startedAt := time.Now()
	m.startedAt.CompareAndSwap(
		nil,
		&startedAt,
	)
}

func (m *Metrics) Uptime() time.Duration {
	serverStart := m.startedAt.Load()
	if serverStart == nil {
		return UptimeNotStarted
	}

	return time.Since(
		*serverStart,
	)
}

func (m *Metrics) OnConnectionAccepted() {
	m.acceptedConns.Inc()
	active := m.activeConns.Inc()

	m.peakConns.Observe(uint64(active))
}

func (m *Metrics) OnConnectionRejected() {
	m.rejectedConns.Inc()
}

func (m *Metrics) OnConnectionClosed() {
	m.closedConns.Inc()
	m.activeConns.Dec()
}

func (m *Metrics) OnMessageReceived(size uint64) {
	m.messagesReceived.Inc()
	m.bytesReceived.Add(size)
}

func (m *Metrics) OnMessageSent(size uint64) {
	m.messagesSent.Inc()
	m.bytesSent.Add(size)
}

func (m *Metrics) OnReadError() {
	m.readErrors.Inc()
}

func (m *Metrics) OnWriteError() {
	m.writeErrors.Inc()
}

func (m *Metrics) OnHandlerError() {
	m.handlerErrors.Inc()
}

func (m *Metrics) OnAcceptError() {
	m.acceptErrors.Inc()
}

type MetricsSnapshot struct {
	AcceptedConns uint64
	RejectedConns uint64
	ClosedConns   uint64
	ActiveConns   int64
	PeakConns     uint64

	MessagesReceived uint64
	MessagesSent     uint64

	BytesReceived uint64
	BytesSent     uint64

	ReadErrors    uint64
	WriteErrors   uint64
	HandlerErrors uint64
	AcceptErrors  uint64

	Uptime time.Duration
}

func (m *Metrics) Snapshot() MetricsSnapshot {
	return MetricsSnapshot{
		AcceptedConns: m.acceptedConns.Value(),
		RejectedConns: m.rejectedConns.Value(),
		ClosedConns:   m.closedConns.Value(),
		ActiveConns:   m.activeConns.Value(),
		PeakConns:     m.peakConns.Value(),

		MessagesReceived: m.messagesReceived.Value(),
		MessagesSent:     m.messagesSent.Value(),

		BytesReceived: m.bytesReceived.Value(),
		BytesSent:     m.bytesSent.Value(),

		ReadErrors:    m.readErrors.Value(),
		WriteErrors:   m.writeErrors.Value(),
		HandlerErrors: m.handlerErrors.Value(),
		AcceptErrors:  m.acceptErrors.Value(),

		Uptime: m.Uptime(),
	}
}
