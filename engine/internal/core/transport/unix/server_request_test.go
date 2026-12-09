package core_transport_unix

import (
	"context"
	"errors"
	"io"
	"net"
	"testing"
	"time"

	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
)

func sendTestRequest(
	t *testing.T,
	conn net.Conn,
	id uint32,
) {
	t.Helper()

	message, err := protocol.NewMessage(
		protocol.TypeRequest,
		id,
		nil,
	)
	if err != nil {
		t.Fatal(err)
	}

	if err := protocol.WriteMessage(conn, message); err != nil {
		t.Fatal(err)
	}
}

func waitRequestSignal(
	t *testing.T,
	ch <-chan struct{},
) {
	t.Helper()

	select {
	case <-ch:
	case <-time.After(3 * time.Second):
		t.Fatal("waiting for request signal timed out")
	}
}

func assertRequestConnectionClosed(
	t *testing.T,
	conn net.Conn,
) {
	t.Helper()

	_, err := protocol.ReadMessage(conn)
	if err == nil {
		t.Fatal("expected connection to be closed")
	}

	var netErr net.Error
	if errors.As(err, &netErr) && netErr.Timeout() {
		t.Fatalf("connection was not closed: %v", err)
	}

	if !errors.Is(err, io.EOF) {
		t.Fatalf("expected EOF, got %v", err)
	}
}

func TestUnixServer_RequestLimit(t *testing.T) {
	started := make(chan struct{}, 2)
	release := make(chan struct{})

	handler := testHandlerFunc(func(
		ctx context.Context,
		conn *Connection,
		message *protocol.Message,
	) error {
		if message.Header.RequestID <= 2 {
			started <- struct{}{}

			select {
			case <-release:
			case <-ctx.Done():
				return ctx.Err()
			}
		}

		return conn.Write(message)
	})

	server, _, _ := startTestServerWithRequestConfig(
		t,
		8,
		2,
		0,
		handler,
	)

	conn1 := dialTestServer(t, server)
	conn2 := dialTestServer(t, server)
	conn3 := dialTestServer(t, server)

	sendTestRequest(t, conn1, 1)
	sendTestRequest(t, conn2, 2)

	waitRequestSignal(t, started)
	waitRequestSignal(t, started)

	sendTestRequest(t, conn3, 3)

	assertRequestConnectionClosed(t, conn3)

	metrics := server.RequestsMetrics()

	if metrics.Active != 2 {
		t.Errorf("active = %d, want 2", metrics.Active)
	}

	if metrics.Overloaded != 1 {
		t.Errorf(
			"overloaded = %d, want 1",
			metrics.Overloaded,
		)
	}

	close(release)

	for _, conn := range []net.Conn{conn1, conn2} {
		if _, err := protocol.ReadMessage(conn); err != nil {
			t.Fatal(err)
		}

		conn.Close()
	}

	waitFor(t, func() bool {
		return server.ConnectionsCount() == 0
	})

	// Проверяем повторное использование освободившихся слотов.
	conn4 := dialTestServer(t, server)

	sendTestRequest(t, conn4, 4)

	if _, err := protocol.ReadMessage(conn4); err != nil {
		t.Fatal(err)
	}

	conn4.Close()

	waitFor(t, func() bool {
		return server.ConnectionsCount() == 0
	})

	metrics = server.RequestsMetrics()

	if metrics.Received != 4 ||
		metrics.Started != 3 ||
		metrics.Completed != 3 ||
		metrics.Rejected != 1 ||
		metrics.Overloaded != 1 ||
		metrics.Active != 0 ||
		metrics.Peak != 2 {
		t.Fatalf("unexpected metrics: %+v", metrics)
	}
}

func TestUnixServer_RequestTimeout(t *testing.T) {
	handler := testHandlerFunc(func(
		ctx context.Context,
		conn *Connection,
		message *protocol.Message,
	) error {
		if message.Header.RequestID == 1 {
			<-ctx.Done()
			return ctx.Err()
		}

		return conn.Write(message)
	})

	server, _, _ := startTestServerWithRequestConfig(
		t,
		4,
		1,
		100*time.Millisecond,
		handler,
	)

	conn := dialTestServer(t, server)

	sendTestRequest(t, conn, 1)

	assertRequestConnectionClosed(t, conn)

	waitFor(t, func() bool {
		return server.ConnectionsCount() == 0
	})

	metrics := server.RequestsMetrics()

	if metrics.Received != 1 ||
		metrics.Started != 1 ||
		metrics.TimedOut != 1 ||
		metrics.Failed != 0 ||
		metrics.Active != 0 {
		t.Fatalf("unexpected metrics: %+v", metrics)
	}

	// После таймаута менеджер должен принимать новые запросы.
	nextConn := dialTestServer(t, server)

	sendTestRequest(t, nextConn, 2)

	if _, err := protocol.ReadMessage(nextConn); err != nil {
		t.Fatal(err)
	}

	nextConn.Close()

	waitFor(t, func() bool {
		return server.ConnectionsCount() == 0
	})

	metrics = server.RequestsMetrics()

	if metrics.Completed != 1 ||
		metrics.TimedOut != 1 ||
		metrics.Active != 0 {
		t.Fatalf("unexpected metrics: %+v", metrics)
	}
}

func TestUnixServer_RequestCancellation(t *testing.T) {
	const count = 8

	started := make(chan struct{}, count)
	cancelled := make(chan struct{}, count)

	handler := testHandlerFunc(func(
		ctx context.Context,
		conn *Connection,
		message *protocol.Message,
	) error {
		started <- struct{}{}

		<-ctx.Done()

		if errors.Is(ctx.Err(), context.Canceled) {
			cancelled <- struct{}{}
		}

		return ctx.Err()
	})

	server, _, _ := startTestServerWithRequestConfig(
		t,
		count,
		count,
		0,
		handler,
	)

	for i := 0; i < count; i++ {
		conn := dialTestServer(t, server)

		sendTestRequest(
			t,
			conn,
			uint32(i+1),
		)
	}

	for i := 0; i < count; i++ {
		waitRequestSignal(t, started)
	}

	if active := server.RequestsMetrics().Active; active != count {
		t.Fatalf("active = %d, want %d", active, count)
	}

	ctx, cancel := context.WithTimeout(
		context.Background(),
		3*time.Second,
	)
	defer cancel()

	if err := server.Shutdown(ctx); err != nil {
		t.Fatal(err)
	}

	for i := 0; i < count; i++ {
		waitRequestSignal(t, cancelled)
	}

	metrics := server.RequestsMetrics()

	if metrics.Received != count ||
		metrics.Started != count ||
		metrics.Cancelled != count ||
		metrics.Active != 0 ||
		metrics.Completed != 0 ||
		metrics.Failed != 0 ||
		metrics.TimedOut != 0 {
		t.Fatalf("unexpected metrics: %+v", metrics)
	}

	if active := server.controller.Active(); active != 0 {
		t.Errorf("active connections = %d, want 0", active)
	}

	if count := server.ConnectionsCount(); count != 0 {
		t.Errorf("connections = %d, want 0", count)
	}
}
