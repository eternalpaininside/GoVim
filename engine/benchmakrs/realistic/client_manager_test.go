package realistic

import (
	"context"
	"testing"
)

func TestClientManager_Resize(t *testing.T) {
	config := DefaultWorkloadConfig()

	server, err := StartServer(t.Context(), config)
	if err != nil {
		t.Fatal(err)
	}

	t.Cleanup(func() {
		if err := server.Close(); err != nil {
			t.Error(err)
		}
	})

	manager := NewClientManager(
		t.Context(),
		server.SocketPath(),
		config.MaxClients,
		func(ctx context.Context, _ uint64, _ *Client) {
			<-ctx.Done()
		},
	)

	t.Cleanup(func() {
		if err := manager.Close(); err != nil {
			t.Error(err)
		}
	})

	for _, target := range []int{
		1, 7, 13, 4, 37, 19, 3, 0, 11, 0,
	} {
		if err := manager.Resize(target); err != nil {
			t.Fatal(err)
		}

		if count := manager.Count(); count != target {
			t.Fatalf(
				"expected %d clients, got %d",
				target,
				count,
			)
		}
	}
}

func TestClientManager_PreservesConnections(t *testing.T) {
	config := DefaultWorkloadConfig()

	server, err := StartServer(t.Context(), config)
	if err != nil {
		t.Fatal(err)
	}

	t.Cleanup(func() {
		if err := server.Close(); err != nil {
			t.Error(err)
		}
	})

	manager := NewClientManager(
		t.Context(),
		server.SocketPath(),
		config.MaxClients,
		func(ctx context.Context, _ uint64, _ *Client) {
			<-ctx.Done()
		},
	)

	t.Cleanup(func() {
		if err := manager.Close(); err != nil {
			t.Error(err)
		}
	})

	if err := manager.Resize(3); err != nil {
		t.Fatal(err)
	}

	original := manager.clients[0]

	if err := manager.Resize(17); err != nil {
		t.Fatal(err)
	}

	if manager.clients[0] != original {
		t.Fatal("original client was replaced")
	}

	if err := manager.Resize(1); err != nil {
		t.Fatal(err)
	}

	if manager.clients[0] != original {
		t.Fatal("original client was replaced")
	}
}
