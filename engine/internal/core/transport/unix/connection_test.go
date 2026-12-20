package core_transport_unix

import (
	"bytes"
	"errors"
	"io"
	"net"
	"sync"
	"testing"
	"time"

	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
)

func TestConnection_ReadWrite(t *testing.T) {
	left, right := net.Pipe()
	defer func() {
		_ = left.Close()
		_ = right.Close()
	}()

	var metrics Metrics

	cfg := Config{
		ReadTimeout:           time.Second,
		WriteTimeout:          time.Second,
		OutBoundQueueCapacity: 64,
	}

	sender := NewConnection(1, left, cfg, &metrics)
	receiver := NewConnection(2, right, cfg, &metrics)

	message, err := protocol.NewMessage(
		protocol.TypeRequest,
		1,
		[]byte("hello govim"),
	)
	if err != nil {
		t.Fatal(err)
	}

	writeErr := make(chan error, 1)

	go func() {
		writeErr <- sender.write(message)
	}()

	received, err := receiver.Read()
	if err != nil {
		t.Fatal(err)
	}

	if err := <-writeErr; err != nil {
		t.Fatal(err)
	}

	if received.Header != message.Header {
		t.Fatal("header mismatch")
	}

	if !bytes.Equal(received.Payload, message.Payload) {
		t.Fatal("payload mismatch")
	}

	snapshot := metrics.Snapshot()

	if snapshot.MessagesReceived != 1 ||
		snapshot.MessagesSent != 1 {
		t.Fatalf("invalid message metrics: %+v", snapshot)
	}

	if snapshot.BytesReceived != message.Size() ||
		snapshot.BytesSent != message.Size() {
		t.Fatalf("invalid byte metrics: %+v", snapshot)
	}
}

func TestConnection_ConcurrentClose(t *testing.T) {
	left, right := net.Pipe()
	defer func() {
		_ = left.Close()
		_ = right.Close()
	}()

	conn := NewConnection(1, left, Config{
		OutBoundQueueCapacity: 64,
	}, nil)

	var wg sync.WaitGroup

	for range 100 {
		wg.Go(func() {
			if err := conn.Close(); err != nil {
				t.Errorf("close error: %v", err)
			}
		})
	}

	wg.Wait()

	if !conn.IsClosed() {
		t.Fatal("expected closed connection")
	}

	if _, err := conn.Read(); !errors.Is(
		err, ErrConnectionClosed,
	) {
		t.Fatalf("unexpected read error: %v", err)
	}

	if err := conn.write(nil); !errors.Is(
		err, ErrConnectionClosed,
	) {
		t.Fatalf("unexpected write error: %v", err)
	}
}

func TestConnection_ReadEOF(t *testing.T) {
	left, right := net.Pipe()
	defer func() {
		_ = left.Close()
		_ = right.Close()
	}()

	var metrics Metrics

	conn := NewConnection(1, left, Config{
		OutBoundQueueCapacity: 64,
	}, &metrics)

	_ = right.Close()

	_, err := conn.Read()

	if !errors.Is(err, io.EOF) {
		t.Fatalf("expected EOF, got %v", err)
	}

	if !conn.IsClosed() {
		t.Fatal("expected closed connection")
	}

	if got := metrics.Snapshot().ReadErrors; got != 0 {
		t.Fatalf("expected 0 read errors, got %d", got)
	}
}

func TestConnection_ReadTimeout(t *testing.T) {
	left, right := net.Pipe()
	defer func() {
		_ = left.Close()
		_ = right.Close()
	}()

	var metrics Metrics

	cfg := Config{
		ReadTimeout:           20 * time.Millisecond,
		OutBoundQueueCapacity: 64,
	}

	conn := NewConnection(1, left, cfg, &metrics)

	_, err := conn.Read()

	var netErr net.Error

	if !errors.As(err, &netErr) || !netErr.Timeout() {
		t.Fatalf("expected timeout, got %v", err)
	}

	if !conn.IsClosed() {
		t.Fatal("expected closed connection")
	}

	if got := metrics.Snapshot().ReadErrors; got != 1 {
		t.Fatalf("expected 1 read error, got %d", got)
	}
}

func TestConnection_WriteTimeout(t *testing.T) {
	left, right := net.Pipe()
	defer func() {
		_ = left.Close()
		_ = right.Close()
	}()

	var metrics Metrics

	cfg := Config{
		WriteTimeout:          20 * time.Millisecond,
		OutBoundQueueCapacity: 64,
	}

	conn := NewConnection(1, left, cfg, &metrics)

	message, err := protocol.NewMessage(
		protocol.TypeRequest,
		1,
		[]byte("test"),
	)
	if err != nil {
		t.Fatal(err)
	}

	err = conn.write(message)

	var netErr net.Error

	if !errors.As(err, &netErr) || !netErr.Timeout() {
		t.Fatalf("expected timeout, got %v", err)
	}

	if !conn.IsClosed() {
		t.Fatal("expected closed connection")
	}

	snapshot := metrics.Snapshot()

	if snapshot.WriteErrors != 1 {
		t.Fatalf("expected 1 write error")
	}

	if snapshot.MessagesSent != 0 ||
		snapshot.BytesSent != 0 {
		t.Fatal("failed message counted as sent")
	}
}

func TestConnection_InvalidMessage(t *testing.T) {
	left, right := net.Pipe()
	defer func() {
		_ = left.Close()
		_ = right.Close()
	}()

	var metrics Metrics

	conn := NewConnection(1, left, Config{
		OutBoundQueueCapacity: 64,
	}, &metrics)

	if err := conn.write(nil); !errors.Is(
		err, protocol.ErrNilMessage,
	) {
		t.Fatalf("unexpected error: %v", err)
	}

	if err := conn.write(&protocol.Message{}); err == nil {
		t.Fatal("expected validation error")
	}

	if conn.IsClosed() {
		t.Fatal("validation error closed connection")
	}

	snapshot := metrics.Snapshot()

	if snapshot.WriteErrors != 0 ||
		snapshot.MessagesSent != 0 ||
		snapshot.BytesSent != 0 {
		t.Fatalf("invalid metrics: %+v", snapshot)
	}
}
