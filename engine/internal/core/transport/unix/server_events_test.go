package core_transport_unix

import (
	"bytes"
	"context"
	"errors"
	"sync"
	"testing"
	"time"

	core_protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
)

func TestUnixServer_SendEvent(t *testing.T) {
	handler := testHandlerFunc(
		func(ctx context.Context, payload []byte) ([]byte, error) {
			return payload, nil
		},
	)

	server, _, _ := startTestServerWithRequestConfig(
		t,
		4,
		4,
		0,
		handler,
	)

	conn := dialTestServer(t, server)
	defer func() {
		_ = conn.Close()
	}()

	waitFor(t, func() bool {
		return server.ConnectionsCount() == 1
	})

	var connectionID uint64

	server.mtx.RLock()
	for id := range server.conns {
		connectionID = id
		break
	}
	server.mtx.RUnlock()

	ctx, cancel := context.WithTimeout(
		context.Background(),
		3*time.Second,
	)
	defer cancel()

	event := rpc.Event{
		ID:      rpc.NewEventID(1, 1),
		Payload: []byte("test event"),
	}

	if err := server.SendEvent(ctx, connectionID, event); err != nil {
		t.Fatalf("send event: %v", err)
	}

	message, err := core_protocol.ReadMessage(conn)
	if err != nil {
		t.Fatalf("read event: %v", err)
	}

	if message.Header.Type != core_protocol.TypeEvent {
		t.Fatalf(
			"unexpected message type: %v",
			message.Header.Type,
		)
	}

	if message.Header.RequestID != 0 {
		t.Fatalf(
			"unexpected request ID: %d",
			message.Header.RequestID,
		)
	}

	received, err := rpc.Decode[rpc.EventID](message.Payload)
	if err != nil {
		t.Fatalf("decode event: %v", err)
	}

	if received.ID != event.ID {
		t.Fatalf(
			"unexpected event ID: got %d, want %d",
			received.ID,
			event.ID,
		)
	}

	if !bytes.Equal(received.Payload, event.Payload) {
		t.Fatalf(
			"unexpected payload: got %q, want %q",
			received.Payload,
			event.Payload,
		)
	}

	err = server.SendEvent(ctx, connectionID+1, event)
	if !errors.Is(err, ErrConnectionNotFound) {
		t.Fatalf(
			"expected ErrConnectionNotFound, got %v",
			err,
		)
	}
}

func TestUnixServer_Broadcast(t *testing.T) {
	const (
		clientsCount = 8
		eventsCount  = 16
	)

	handler := testHandlerFunc(
		func(ctx context.Context, payload []byte) ([]byte, error) {
			return payload, nil
		},
	)

	server, _, _ := startTestServerWithRequestConfig(
		t,
		clientsCount,
		clientsCount,
		0,
		handler,
	)

	readers := make([]func() (*core_protocol.Message, error), 0, clientsCount)

	for range clientsCount {
		conn := dialTestServer(t, server)
		defer func() {
			_ = conn.Close()
		}()

		readers = append(readers, func() (*core_protocol.Message, error) {
			return core_protocol.ReadMessage(conn)
		})
	}

	waitFor(t, func() bool {
		return server.ConnectionsCount() == clientsCount
	})

	ctx, cancel := context.WithTimeout(
		context.Background(),
		5*time.Second,
	)
	defer cancel()

	for i := range eventsCount {
		event := rpc.Event{
			ID:      rpc.NewEventID(1, uint16(i+1)),
			Payload: bytes.Repeat([]byte{byte(i)}, 1024),
		}

		if err := server.Broadcast(ctx, event); err != nil {
			t.Fatalf("broadcast event %d: %v", i, err)
		}

		for clientID, read := range readers {
			message, err := read()
			if err != nil {
				t.Fatalf("client %d read: %v", clientID, err)
			}

			if message.Header.Type != core_protocol.TypeEvent {
				t.Fatalf(
					"client %d: unexpected message type %v",
					clientID,
					message.Header.Type,
				)
			}

			if message.Header.RequestID != 0 {
				t.Fatalf("client %d: unexpected request ID", clientID)
			}

			received, err := rpc.Decode[rpc.EventID](message.Payload)
			if err != nil {
				t.Fatalf("client %d decode: %v", clientID, err)
			}

			if received.ID != event.ID {
				t.Fatalf(
					"client %d: event ID got %d, want %d",
					clientID,
					received.ID,
					event.ID,
				)
			}

			if !bytes.Equal(received.Payload, event.Payload) {
				t.Fatalf("client %d: payload mismatch", clientID)
			}
		}
	}
}

func TestUnixServer_ConcurrentResponsesAndEvents(t *testing.T) {
	const (
		requestsCount = 16
		eventsCount   = 16
	)

	release := make(chan struct{})
	started := make(chan struct{}, requestsCount)

	handler := testHandlerFunc(
		func(ctx context.Context, payload []byte) ([]byte, error) {
			started <- struct{}{}

			select {
			case <-release:
				return payload, nil
			case <-ctx.Done():
				return nil, ctx.Err()
			}
		},
	)

	server, _, _ := startTestServerWithRequestConfig(
		t,
		4,
		requestsCount,
		0,
		handler,
	)

	conn := dialTestServer(t, server)
	defer func() {
		_ = conn.Close()
	}()

	ctx, cancel := context.WithTimeout(
		context.Background(),
		5*time.Second,
	)
	defer cancel()

	for i := range requestsCount {
		sendTestRequest(t, conn, uint32(i+1))
	}

	for range requestsCount {
		select {
		case <-started:
		case <-ctx.Done():
			t.Fatal("handlers did not start")
		}
	}

	eventErrCh := make(chan error, 1)

	go func() {
		defer close(eventErrCh)

		close(release)

		for i := range eventsCount {
			event := rpc.Event{
				ID: rpc.NewEventID(1, uint16(i+1)),
				Payload: bytes.Repeat(
					[]byte{byte(i + 1)},
					4096,
				),
			}

			if err := server.Broadcast(ctx, event); err != nil {
				eventErrCh <- err
				return
			}
		}
	}()

	responses := make(map[uint32]bool, requestsCount)
	events := make(map[rpc.EventID]bool, eventsCount)

	for range requestsCount + eventsCount {
		message, err := core_protocol.ReadMessage(conn)
		if err != nil {
			t.Fatalf("read message: %v", err)
		}

		switch message.Header.Type {
		case core_protocol.TypeResponse:
			id := message.Header.RequestID

			if id == 0 || id > requestsCount {
				t.Fatalf("unexpected request ID: %d", id)
			}

			if responses[id] {
				t.Fatalf("duplicate response: %d", id)
			}

			response, err := rpc.DecodeResponse(message.Payload)
			if err != nil {
				t.Fatalf("decode response: %v", err)
			}

			if response.Status != rpc.StatusOK {
				t.Fatalf("unexpected response status: %v", response.Status)
			}

			if !bytes.Equal(response.Payload, []byte{byte(id)}) {
				t.Fatalf("response %d: payload mismatch", id)
			}

			responses[id] = true

		case core_protocol.TypeEvent:
			if message.Header.RequestID != 0 {
				t.Fatal("unexpected event request ID")
			}

			event, err := rpc.Decode[rpc.EventID](message.Payload)
			if err != nil {
				t.Fatalf("decode event: %v", err)
			}

			if events[event.ID] {
				t.Fatalf("duplicate event: %d", event.ID)
			}

			id := event.ID.EventID()

			if event.ID.ServiceID() != 1 ||
				id == 0 ||
				id > eventsCount {
				t.Fatalf("unexpected event ID: %d", event.ID)
			}

			expected := bytes.Repeat([]byte{byte(id)}, 4096)

			if !bytes.Equal(event.Payload, expected) {
				t.Fatalf("event %d: payload mismatch", event.ID)
			}

			events[event.ID] = true

		default:
			t.Fatalf(
				"unexpected message type: %v",
				message.Header.Type,
			)
		}
	}

	select {
	case err := <-eventErrCh:
		if err != nil {
			t.Fatalf("broadcast: %v", err)
		}
	case <-ctx.Done():
		t.Fatal("broadcast did not complete")
	}

	if len(responses) != requestsCount {
		t.Fatalf(
			"responses: got %d, want %d",
			len(responses),
			requestsCount,
		)
	}

	if len(events) != eventsCount {
		t.Fatalf(
			"events: got %d, want %d",
			len(events),
			eventsCount,
		)
	}
}

func TestUnixServer_ShutdownDuringBroadcast(t *testing.T) {
	handler := testHandlerFunc(
		func(ctx context.Context, payload []byte) ([]byte, error) {
			return payload, nil
		},
	)

	server, _, _ := startTestServerWithRequestConfig(
		t,
		4,
		4,
		0,
		handler,
	)

	conn := dialTestServer(t, server)
	defer func() {
		_ = conn.Close()
	}()

	waitFor(t, func() bool {
		return server.ConnectionsCount() == 1
	})

	var serverConn *Connection

	server.mtx.RLock()
	for _, c := range server.conns {
		serverConn = c
		break
	}
	server.mtx.RUnlock()

	event := rpc.Event{
		ID:      rpc.NewEventID(1, 1),
		Payload: []byte("shutdown test"),
	}

	message := server.pool.Acquire()

	if err := server.prepareEvent(message, event); err != nil {
		server.pool.Release(message)
		t.Fatalf("prepare event: %v", err)
	}

	writerBlocked := make(chan struct{})
	writerRelease := make(chan struct{})

	var once sync.Once

	unblock := func() {
		once.Do(func() {
			close(writerRelease)
		})
	}

	defer unblock()

	if err := serverConn.enqueue(outboundMessage{
		message: message,
		release: func() {
			close(writerBlocked)
			<-writerRelease

			server.pool.Release(message)
		},
	}); err != nil {
		server.pool.Release(message)
		t.Fatalf("enqueue: %v", err)
	}

	select {
	case <-writerBlocked:
	case <-time.After(3 * time.Second):
		t.Fatal("writer did not reach release callback")
	}

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	broadcastDone := make(chan error, 1)

	go func() {
		broadcastDone <- server.Broadcast(ctx, event)
	}()

	// Первый слот занят заблокированным Write Loop.
	// Второй слот принадлежит Broadcast.
	waitFor(t, func() bool {
		return len(serverConn.outbound.messages) == 1
	})

	cancel()

	select {
	case err := <-broadcastDone:
		if !errors.Is(err, context.Canceled) {
			t.Fatalf("expected context.Canceled, got %v", err)
		}

	case <-time.After(3 * time.Second):
		t.Fatal("broadcast did not return after cancellation")
	}

	shutdownDone := make(chan error, 1)

	go func() {
		ctx, cancel := context.WithTimeout(
			context.Background(),
			3*time.Second,
		)
		defer cancel()

		shutdownDone <- server.Shutdown(ctx)
	}()

	waitFor(t, func() bool {
		return server.State() != ServerRunning
	})

	if server.State() != ServerStopping {
		t.Fatal("server stopped before writer completed")
	}

	select {
	case err := <-shutdownDone:
		t.Fatalf("premature shutdown: %v", err)
	default:
	}

	unblock()

	select {
	case err := <-shutdownDone:
		if err != nil {
			t.Fatalf("shutdown: %v", err)
		}

	case <-time.After(3 * time.Second):
		t.Fatal("shutdown did not complete")
	}

	if server.State() != ServerStopped {
		t.Fatalf("unexpected server state: %v", server.State())
	}

	if active := serverConn.outbound.limiter.Active(); active != 0 {
		t.Fatalf("outbound reservation leak: %d", active)
	}

	err := server.Broadcast(context.Background(), event)

	if !errors.Is(err, ErrServerClosed) {
		t.Fatalf("expected ErrServerClosed, got %v", err)
	}
}
