package core_transport_unix

import (
	"bytes"
	"context"
	"errors"
	"testing"

	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
)

func TestUnixServer_RPC(t *testing.T) {
	router := rpc.NewRouter()

	echoMethod := rpc.NewMethodID(1, 1)
	failMethod := rpc.NewMethodID(1, 2)
	unknownMethod := rpc.NewMethodID(1, 3)

	if err := router.Register(
		echoMethod,
		func(
			_ context.Context,
			payload []byte,
		) ([]byte, error) {
			return payload, nil
		},
	); err != nil {
		t.Fatal(err)
	}

	if err := router.Register(
		failMethod,
		func(
			_ context.Context,
			_ []byte,
		) ([]byte, error) {
			return nil, errors.New("internal failure")
		},
	); err != nil {
		t.Fatal(err)
	}

	server, _, _ := startTestServer(t, 8, router)
	conn := dialTestServer(t, server)

	exchange := func(
		id uint32,
		payload []byte,
	) rpc.Response {
		t.Helper()

		message, err := protocol.NewMessage(
			protocol.TypeRequest,
			id,
			payload,
		)
		if err != nil {
			t.Fatal(err)
		}

		if err := protocol.WriteMessage(
			conn,
			message,
		); err != nil {
			t.Fatal(err)
		}

		response, err := protocol.ReadMessage(conn)
		if err != nil {
			t.Fatal(err)
		}

		if response.Header.Type != protocol.TypeResponse ||
			response.Header.RequestID != id {
			t.Fatalf(
				"unexpected header: %+v",
				response.Header,
			)
		}

		result, err := rpc.DecodeResponse(response.Payload)
		if err != nil {
			t.Fatal(err)
		}

		return result
	}

	call := func(
		id uint32,
		method rpc.MethodID,
		payload []byte,
	) rpc.Response {
		t.Helper()

		data, err := rpc.EncodeCall(rpc.Call{
			Method:  method,
			Payload: payload,
		})
		if err != nil {
			t.Fatal(err)
		}

		return exchange(id, data)
	}

	// Successful execution.
	payload := []byte("hello govim")

	result := call(1, echoMethod, payload)

	if !result.IsSuccess() ||
		!bytes.Equal(result.Payload, payload) {
		t.Fatalf("unexpected response: %+v", result)
	}

	// Unknown method.
	result = call(2, unknownMethod, nil)

	if result.Status != rpc.StatusMethodNotFound {
		t.Fatalf("unexpected status: %d", result.Status)
	}

	// Malformed RPC call.
	result = exchange(3, []byte{1, 2})

	if result.Status != rpc.StatusInvalidRequest {
		t.Fatalf("unexpected status: %d", result.Status)
	}

	// Internal handler error.
	result = call(4, failMethod, nil)

	if result.Status != rpc.StatusInternalError {
		t.Fatalf("unexpected status: %d", result.Status)
	}

	if len(result.Payload) != 0 {
		t.Fatal("internal error details leaked")
	}

	// Connection remains usable after RPC errors.
	result = call(5, echoMethod, payload)

	if !result.IsSuccess() ||
		!bytes.Equal(result.Payload, payload) {
		t.Fatalf("unexpected response: %+v", result)
	}

	metrics := server.RequestsMetrics()

	if metrics.Received != 5 ||
		metrics.Started != 5 ||
		metrics.Completed != 2 ||
		metrics.Failed != 3 ||
		metrics.Active != 0 {
		t.Fatalf("unexpected metrics: %+v", metrics)
	}
}
