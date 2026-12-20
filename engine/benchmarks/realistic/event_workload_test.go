package realistic

import (
	"context"
	"testing"
	"time"
)

func TestRunner_Events(t *testing.T) {
	config := DefaultWorkloadConfig()

	config.MinClients = 3
	config.MaxClients = 8

	config.MinPhaseDuration = 50 * time.Millisecond
	config.MaxPhaseDuration = 100 * time.Millisecond

	config.MinEventInterval = time.Millisecond
	config.MaxEventInterval = 5 * time.Millisecond

	runner, err := NewRunner(config)
	if err != nil {
		t.Fatal(err)
	}

	result, err := runner.RunMode(
		context.Background(),
		500*time.Millisecond,
		WorkloadEvents,
	)
	if err != nil {
		t.Fatal(err)
	}

	if result.Metrics.Successful == 0 {
		t.Fatal("no successful RPC requests")
	}

	if result.Events.Attempted == 0 {
		t.Fatal("no event attempts")
	}

	if result.Events.Received == 0 {
		t.Fatal("no received events")
	}

	if result.Events.Received > result.Events.Attempted {
		t.Fatal("unexpected event count")
	}

	if result.Events.Attempted !=
		result.Events.Sent+result.Events.Failed {
		t.Fatal("inconsistent event metrics")
	}

	t.Logf(
		"phases=%d rps=%.2f eps=%.2f sent=%d received=%d failed=%d p99=%s",
		result.Phases,
		result.RPS(),
		result.EPS(),
		result.Events.Sent,
		result.Events.Received,
		result.Events.Failed,
		result.Events.P99,
	)

	delivery := result.Delivery

	if delivery.Duplicates != 0 {
		t.Fatalf("duplicate events: %d", delivery.Duplicates)
	}

	if delivery.Unknown != 0 {
		t.Fatalf("unknown events: %d", delivery.Unknown)
	}

	if delivery.Attempted != result.Events.Attempted {
		t.Fatal("attempted events count mismatch")
	}

	if delivery.Sent != result.Events.Sent {
		t.Fatal("sent events count mismatch")
	}

	if delivery.Received != result.Events.Received {
		t.Fatal("received events count mismatch")
	}
}

func TestRunner_EventsStableClients(t *testing.T) {
	config := DefaultWorkloadConfig()

	config.MinClients = 5
	config.MaxClients = 5

	config.MinEventInterval = time.Millisecond
	config.MaxEventInterval = 5 * time.Millisecond

	runner, err := NewRunner(config)
	if err != nil {
		t.Fatal(err)
	}

	result, err := runner.RunMode(
		t.Context(),
		time.Second,
		WorkloadEvents,
	)
	if err != nil {
		t.Fatal(err)
	}

	events := result.Events
	delivery := result.Delivery

	if events.Received == 0 {
		t.Fatal("no received events")
	}

	if delivery.Duplicates != 0 {
		t.Fatalf("duplicate events: %d", delivery.Duplicates)
	}

	if delivery.Unknown != 0 {
		t.Fatalf("unknown events: %d", delivery.Unknown)
	}

	if result.Metrics.Failed != 0 {
		t.Fatalf("failed RPC requests: %d", result.Metrics.Failed)
	}

	t.Logf(
		"attempted=%d sent=%d received=%d failed=%d missing=%d",
		events.Attempted,
		events.Sent,
		events.Received,
		events.Failed,
		delivery.Missing,
	)
}
