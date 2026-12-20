package core_transport_unix

import (
	"context"
	"errors"
	"net"
	"sync"
	"testing"
	"time"
)

func TestUnixServer_ConcurrentConnections(t *testing.T) {
	const (
		limit   = 16
		clients = 128
	)

	server, _, _ := startTestServer(
		t,
		limit,
		testHandlerFunc(echoHandler),
	)

	var wg sync.WaitGroup

	start := make(chan struct{})
	connections := make(chan net.Conn, clients)

	for range clients {
		wg.Go(func() {
			<-start

			conn, err := net.DialTimeout(
				"unix",
				server.SocketPath(),
				3*time.Second,
			)
			if err != nil {
				t.Errorf("dial: %v", err)
				return
			}

			connections <- conn
		})
	}

	close(start)

	wg.Wait()
	close(connections)

	for conn := range connections {
		t.Cleanup(func() {
			_ = conn.Close()
		})
	}

	waitFor(t, func() bool {
		snapshot := server.Metrics()

		return snapshot.AcceptedConns+
			snapshot.RejectedConns == clients
	})

	snapshot := server.Metrics()

	if snapshot.AcceptedConns != limit ||
		snapshot.RejectedConns != clients-limit ||
		snapshot.ActiveConns != limit ||
		snapshot.PeakConns != limit {
		t.Fatalf("unexpected metrics: %+v", snapshot)
	}

	if got := server.controller.Active(); got != limit {
		t.Fatalf("active: got %d, want %d", got, limit)
	}

	if got := server.ConnectionsCount(); got != limit {
		t.Fatalf("connections: got %d, want %d", got, limit)
	}
}

func TestUnixServer_RegisterAfterClose(t *testing.T) {
	server, _, _ := startTestServer(
		t,
		1,
		testHandlerFunc(echoHandler),
	)

	ctx, cancel := context.WithTimeout(
		context.Background(),
		3*time.Second,
	)
	defer cancel()

	if err := server.Shutdown(ctx); err != nil {
		t.Fatal(err)
	}

	if !server.controller.TryAcquire() {
		t.Fatal("failed to acquire slot")
	}

	rawConn, peer := net.Pipe()
	defer func() {
		_ = rawConn.Close()
		_ = peer.Close()
	}()

	if err := peer.SetReadDeadline(
		time.Now().Add(time.Second),
	); err != nil {
		t.Fatal(err)
	}

	server.registerConnection(ctx, rawConn)

	if got := server.controller.Active(); got != 0 {
		t.Fatalf("admission slot leaked: %d", got)
	}

	if got := server.ConnectionsCount(); got != 0 {
		t.Fatalf("unexpected connections: %d", got)
	}

	if got := server.Metrics().RejectedConns; got != 1 {
		t.Fatalf("rejected: got %d, want 1", got)
	}

	var buf [1]byte

	if _, err := peer.Read(buf[:]); err == nil {
		t.Fatal("connection was not closed")
	} else {
		var netErr net.Error

		if errors.As(err, &netErr) && netErr.Timeout() {
			t.Fatal("connection was not closed")
		}
	}
}
