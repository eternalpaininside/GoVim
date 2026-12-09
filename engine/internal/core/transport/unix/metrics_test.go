package core_transport_unix

import (
	"sync"
	"testing"
	"time"
)

func TestMetrics_Connections(t *testing.T) {
	var m Metrics

	m.OnConnectionAccepted()
	m.OnConnectionAccepted()
	m.OnConnectionAccepted()

	m.OnConnectionRejected()
	m.OnConnectionClosed()

	snapshot := m.Snapshot()

	if snapshot.AcceptedConns != 3 {
		t.Errorf("expected 3 accepted connections")
	}

	if snapshot.RejectedConns != 1 {
		t.Errorf("expected 1 rejected connection")
	}

	if snapshot.ClosedConns != 1 {
		t.Errorf("expected 1 closed connection")
	}

	if snapshot.ActiveConns != 2 {
		t.Errorf("expected 2 active connections")
	}

	if snapshot.PeakConns != 3 {
		t.Errorf("expected 3 peak connections")
	}
}

func TestMetrics_Traffic(t *testing.T) {
	var m Metrics

	m.OnMessageReceived(128)
	m.OnMessageReceived(256)

	m.OnMessageSent(64)
	m.OnMessageSent(128)

	snapshot := m.Snapshot()

	if snapshot.MessagesReceived != 2 {
		t.Errorf("expected 2 received messages")
	}

	if snapshot.BytesReceived != 384 {
		t.Errorf("expected 384 received bytes")
	}

	if snapshot.MessagesSent != 2 {
		t.Errorf("expected 2 sent messages")
	}

	if snapshot.BytesSent != 192 {
		t.Errorf("expected 192 sent bytes")
	}
}

func TestMetrics_Uptime(t *testing.T) {
	var m Metrics

	if got := m.Uptime(); got != -1 {
		t.Fatalf("expected -1, got %v", got)
	}

	m.OnServerStarted()

	startedAt := m.startedAt.Load()

	if startedAt == nil {
		t.Fatal("expected initialized startedAt")
	}

	m.OnServerStarted()

	if m.startedAt.Load() != startedAt {
		t.Fatal("startedAt was overwritten")
	}

	uptime := m.Uptime()

	if uptime < 0 {
		t.Fatalf("negative uptime: %v", uptime)
	}

	if uptime > time.Since(*startedAt) {
		t.Fatal("invalid uptime")
	}
}

func TestMetrics_Concurrent(t *testing.T) {
	var m Metrics
	var wg sync.WaitGroup

	const workers = 100
	const iterations = 1000
	const total = workers * iterations

	for range workers {
		wg.Go(func() {
			for range iterations {
				m.OnConnectionAccepted()
				m.OnConnectionRejected()

				m.OnMessageReceived(128)
				m.OnMessageSent(64)

				m.OnReadError()
				m.OnWriteError()
				m.OnHandlerError()
				m.OnAcceptError()

				m.OnConnectionClosed()

				_ = m.Snapshot()
			}
		})
	}

	wg.Wait()

	want := MetricsSnapshot{
		AcceptedConns:    total,
		RejectedConns:    total,
		ClosedConns:      total,
		ActiveConns:      0,
		MessagesReceived: total,
		MessagesSent:     total,
		BytesReceived:    total * 128,
		BytesSent:        total * 64,
		ReadErrors:       total,
		WriteErrors:      total,
		HandlerErrors:    total,
		AcceptErrors:     total,
		Uptime:           -1,
	}

	got := m.Snapshot()

	if got.PeakConns == 0 || got.PeakConns > workers {
		t.Fatalf("invalid peak: %d", got.PeakConns)
	}

	want.PeakConns = got.PeakConns

	if got != want {
		t.Fatalf(
			"unexpected snapshot:\ngot:  %+v\nwant: %+v",
			got,
			want,
		)
	}
}
