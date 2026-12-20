package core_transport_unix

import (
	"bytes"
	"context"
	"errors"
	"net"
	"os"
	"path/filepath"
	"sync"
	"testing"
	"time"

	core_logger "github.com/eternalpaininside/GoVim/engine/internal/core/logger"
	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
	"go.uber.org/zap"
)

type testHandlerFunc func(
	ctx context.Context,
	payload []byte,
) ([]byte, error)

func (f testHandlerFunc) Handle(
	ctx context.Context,
	payload []byte,
) ([]byte, error) {
	return f(ctx, payload)
}

func waitFor(t *testing.T, condition func() bool) {
	t.Helper()

	timer := time.NewTimer(3 * time.Second)
	defer timer.Stop()

	ticker := time.NewTicker(time.Millisecond)
	defer ticker.Stop()

	for {
		if condition() {
			return
		}

		select {
		case <-timer.C:
			t.Fatal("condition timeout")

		case <-ticker.C:
		}
	}
}

func startTestServerWithRequestConfig(
	t *testing.T,
	maxConnections int,
	maxConcurrentRequests int64,
	requestTimeout time.Duration,
	handler Handler,
) (*UnixServer, context.CancelFunc, <-chan struct{}) {
	t.Helper()

	dir, err := os.MkdirTemp("/tmp", "gv-")
	if err != nil {
		t.Fatal(err)
	}

	t.Cleanup(func() {
		_ = os.RemoveAll(dir)
	})

	logger := &core_logger.Logger{
		Logger: zap.NewNop(),
	}

	cfg := Config{
		SocketPath:            filepath.Join(dir, "s.sock"),
		MaxConnections:        maxConnections,
		MaxConcurrentRequests: int64(maxConcurrentRequests),
		OutBoundQueueCapacity: 64,
		RequestTimeout:        requestTimeout,
		ReadTimeout:           0,
		WriteTimeout:          time.Second,
		EventTimeout:          3 * time.Second,
		ShutdownTimeout:       3 * time.Second,
	}

	server, err := NewServer(cfg, logger, handler)
	if err != nil {
		t.Fatal(err)
	}

	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})

	go func() {
		defer close(done)

		if err := server.Run(ctx); err != nil {
			t.Errorf("server run: %v", err)
		}
	}()

	t.Cleanup(func() {
		cancel()

		select {
		case <-done:
		case <-time.After(5 * time.Second):
			t.Error("server did not stop")
		}
	})

	waitFor(t, server.IsRunning)

	return server, cancel, done
}

func startTestServer(
	t *testing.T,
	maxConnections int,
	handler Handler,
) (*UnixServer, context.CancelFunc, <-chan struct{}) {
	t.Helper()

	return startTestServerWithRequestConfig(
		t,
		maxConnections,
		int64(maxConnections),
		0,
		handler,
	)
}

func dialTestServer(
	t *testing.T,
	server *UnixServer,
) net.Conn {
	t.Helper()

	conn, err := net.DialTimeout(
		"unix",
		server.SocketPath(),
		time.Second,
	)
	if err != nil {
		t.Fatal(err)
	}

	t.Cleanup(func() {
		_ = conn.Close()
	})

	if err := conn.SetDeadline(
		time.Now().Add(3 * time.Second),
	); err != nil {
		t.Fatal(err)
	}

	return conn
}

func echoHandler(
	_ context.Context,
	payload []byte,
) ([]byte, error) {
	return payload, nil
}

func TestUnixServer_Lifecycle(t *testing.T) {
	server, cancel, done := startTestServer(
		t,
		10,
		testHandlerFunc(echoHandler),
	)

	if !server.IsRunning() {
		t.Fatal("server is not running")
	}

	if server.ConnectionsCount() != 0 {
		t.Fatal("unexpected active connections")
	}

	if err := server.Run(context.Background()); !errors.Is(
		err, ErrServerAlreadyStarted,
	) {
		t.Fatalf("unexpected run error: %v", err)
	}

	cancel()

	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("server shutdown timeout")
	}

	if server.IsRunning() {
		t.Fatal("server is still running")
	}

	if err := server.Run(context.Background()); !errors.Is(
		err, ErrServerClosed,
	) {
		t.Fatalf("unexpected restart error: %v", err)
	}

	if _, err := os.Lstat(server.SocketPath()); !os.IsNotExist(err) {
		t.Fatalf("socket was not removed: %v", err)
	}
}

func TestUnixServer_MessageExchange(t *testing.T) {
	server, _, _ := startTestServer(
		t,
		10,
		testHandlerFunc(echoHandler),
	)

	conn := dialTestServer(t, server)

	message, err := protocol.NewMessage(
		protocol.TypeRequest,
		1,
		[]byte("hello govim"),
	)
	if err != nil {
		t.Fatal(err)
	}

	if err := protocol.WriteMessage(conn, message); err != nil {
		t.Fatal(err)
	}

	response, err := protocol.ReadMessage(conn)
	if err != nil {
		t.Fatal(err)
	}

	if response.Header.Type != protocol.TypeResponse ||
		response.Header.RequestID != message.Header.RequestID {
		t.Fatal("header mismatch")
	}

	result, err := rpc.DecodeResponse(response.Payload)
	if err != nil {
		t.Fatal(err)
	}

	if result.Status != rpc.StatusOK {
		t.Fatalf("unexpected status: %d", result.Status)
	}

	if !bytes.Equal(result.Payload, message.Payload) {
		t.Fatal("payload mismatch")
	}

	waitFor(t, func() bool {
		return server.Metrics().MessagesSent == 1
	})

	snapshot := server.Metrics()

	if snapshot.AcceptedConns != 1 ||
		snapshot.ActiveConns != 1 ||
		snapshot.MessagesReceived != 1 ||
		snapshot.MessagesSent != 1 ||
		snapshot.BytesReceived != message.Size() ||
		snapshot.BytesSent != response.Size() {
		t.Fatalf("unexpected metrics: %+v", snapshot)
	}

	_ = conn.Close()

	waitFor(t, func() bool {
		return server.ConnectionsCount() == 0
	})

	snapshot = server.Metrics()

	if snapshot.ClosedConns != 1 ||
		snapshot.ActiveConns != 0 {
		t.Fatalf("unexpected metrics: %+v", snapshot)
	}
}

func TestUnixServer_MaxConnections(t *testing.T) {
	server, _, _ := startTestServer(
		t,
		2,
		testHandlerFunc(echoHandler),
	)

	first := dialTestServer(t, server)
	dialTestServer(t, server)

	waitFor(t, func() bool {
		return server.ConnectionsCount() == 2
	})

	if got := server.controller.Active(); got != 2 {
		t.Fatalf("admission active: got %d, want 2", got)
	}

	third := dialTestServer(t, server)

	waitFor(t, func() bool {
		return server.Metrics().RejectedConns == 1
	})

	snapshot := server.Metrics()

	if snapshot.AcceptedConns != 2 ||
		snapshot.ActiveConns != 2 ||
		snapshot.PeakConns != 2 {
		t.Fatalf("unexpected metrics: %+v", snapshot)
	}

	var buf [1]byte

	if _, err := third.Read(buf[:]); err == nil {
		t.Fatal("rejected connection is still open")
	} else {
		var netErr net.Error

		if errors.As(err, &netErr) && netErr.Timeout() {
			t.Fatal("rejected connection was not closed")
		}
	}

	_ = first.Close()

	waitFor(t, func() bool {
		return server.ConnectionsCount() == 1
	})

	dialTestServer(t, server)

	waitFor(t, func() bool {
		return server.ConnectionsCount() == 2 &&
			server.controller.Active() == 2
	})

	snapshot = server.Metrics()

	if snapshot.AcceptedConns != 3 ||
		snapshot.RejectedConns != 1 ||
		snapshot.ClosedConns != 1 ||
		snapshot.PeakConns != 2 {
		t.Fatalf("unexpected metrics: %+v", snapshot)
	}
}

func TestUnixServer_ConcurrentShutdown(t *testing.T) {
	server, _, done := startTestServer(
		t,
		32,
		testHandlerFunc(echoHandler),
	)

	const connections = 20

	for range connections {
		dialTestServer(t, server)
	}

	waitFor(t, func() bool {
		return server.ConnectionsCount() == connections
	})

	var wg sync.WaitGroup

	for range 100 {
		wg.Go(func() {
			ctx, cancel := context.WithTimeout(
				context.Background(),
				3*time.Second,
			)
			defer cancel()

			if err := server.Shutdown(ctx); err != nil {
				t.Errorf("shutdown error: %v", err)
			}
		})
	}

	wg.Wait()

	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("server did not stop")
	}

	if server.IsRunning() {
		t.Fatal("server is still running")
	}

	if server.ConnectionsCount() != 0 {
		t.Fatal("connections were not removed")
	}

	snapshot := server.Metrics()

	if snapshot.ActiveConns != 0 ||
		snapshot.AcceptedConns != connections ||
		snapshot.ClosedConns != connections ||
		snapshot.PeakConns != connections {
		t.Fatalf("unexpected metrics: %+v", snapshot)
	}

	if got := server.controller.Active(); got != 0 {
		t.Fatalf("admission slots leaked: %d", got)
	}
}

func TestUnixServer_ShutdownTimeout(t *testing.T) {
	entered := make(chan struct{})
	release := make(chan struct{})

	var once sync.Once

	unblock := func() {
		once.Do(func() {
			close(release)
		})
	}

	handler := testHandlerFunc(func(
		_ context.Context,
		_ []byte,
	) ([]byte, error) {
		close(entered)

		<-release

		return nil, nil
	})

	server, _, done := startTestServer(
		t,
		10,
		handler,
	)

	t.Cleanup(unblock)

	conn := dialTestServer(t, server)

	message, err := protocol.NewMessage(
		protocol.TypeRequest,
		1,
		nil,
	)
	if err != nil {
		t.Fatal(err)
	}

	if err := protocol.WriteMessage(conn, message); err != nil {
		t.Fatal(err)
	}

	select {
	case <-entered:
	case <-time.After(3 * time.Second):
		t.Fatal("handler was not started")
	}

	ctx, cancel := context.WithTimeout(
		context.Background(),
		50*time.Millisecond,
	)
	defer cancel()

	err = server.Shutdown(ctx)

	if !errors.Is(err, context.DeadlineExceeded) {
		t.Fatalf("expected deadline exceeded, got %v", err)
	}

	if got := server.controller.Active(); got != 1 {
		t.Fatalf("premature slot release: %d", got)
	}

	unblock()

	ctx2, cancel2 := context.WithTimeout(
		context.Background(),
		3*time.Second,
	)
	defer cancel2()

	if err := server.Shutdown(ctx2); err != nil {
		t.Fatalf("second shutdown failed: %v", err)
	}

	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("server did not stop")
	}

	if server.ConnectionsCount() != 0 {
		t.Fatal("connections were not removed")
	}
}
