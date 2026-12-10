package core_transport_unix

import (
	"context"
	"errors"
	"net"
	"testing"
	"time"

	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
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
		[]byte{byte(id)},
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

func assertResponseStatus(
	t *testing.T,
	conn net.Conn,
	requestID uint32,
	status rpc.StatusCode,
) {
	t.Helper()

	message, err := protocol.ReadMessage(conn)
	if err != nil {
		t.Fatal(err)
	}

	if message.Header.Type != protocol.TypeResponse ||
		message.Header.RequestID != requestID {
		t.Fatalf("unexpected header: %+v", message.Header)
	}

	response, err := rpc.DecodeResponse(message.Payload)
	if err != nil {
		t.Fatal(err)
	}

	if response.Status != status {
		t.Fatalf(
			"status = %d, want %d",
			response.Status,
			status,
		)
	}
}

func TestUnixServer_RequestLimit(t *testing.T) {
	started := make(chan struct{}, 2)
	release := make(chan struct{})

	handler := testHandlerFunc(func(
		ctx context.Context,
		payload []byte,
	) ([]byte, error) {
		if payload[0] <= 2 {
			started <- struct{}{}

			select {
			case <-release:
			case <-ctx.Done():
				return nil, ctx.Err()
			}
		}

		return payload, nil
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

	assertResponseStatus(
		t, conn3,
		3, rpc.StatusOverloaded,
	)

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

	assertResponseStatus(t, conn1, 1, rpc.StatusOK)
	assertResponseStatus(t, conn2, 2, rpc.StatusOK)

	// Повторный запрос через ранее перегруженное соединение.
	sendTestRequest(t, conn3, 4)

	assertResponseStatus(t, conn3, 4, rpc.StatusOK)

	conn1.Close()
	conn2.Close()
	conn3.Close()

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
		payload []byte,
	) ([]byte, error) {
		if payload[0] == 1 {
			<-ctx.Done()
			return nil, ctx.Err()
		}

		return payload, nil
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

	assertResponseStatus(t, conn, 1, rpc.StatusTimeout)
	metrics := server.RequestsMetrics()

	if metrics.Received != 1 ||
		metrics.Started != 1 ||
		metrics.TimedOut != 1 ||
		metrics.Failed != 0 ||
		metrics.Active != 0 {
		t.Fatalf("unexpected metrics: %+v", metrics)
	}

	// Проверяем повторное использование соединения после timeout.
	sendTestRequest(t, conn, 2)

	assertResponseStatus(t, conn, 2, rpc.StatusOK)

	conn.Close()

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
		_ []byte,
	) ([]byte, error) {
		started <- struct{}{}

		<-ctx.Done()

		if errors.Is(ctx.Err(), context.Canceled) {
			cancelled <- struct{}{}
		}

		return nil, ctx.Err()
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
