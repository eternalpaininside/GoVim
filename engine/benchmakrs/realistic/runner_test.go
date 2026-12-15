package realistic

import (
	"testing"
	"time"
)

func TestRunner_RPC(t *testing.T) {
	config := DefaultWorkloadConfig()

	config.MinClients = 1
	config.MaxClients = 7

	config.MinPhaseDuration = 10 * time.Millisecond
	config.MaxPhaseDuration = 30 * time.Millisecond

	runner, err := NewRunner(config)
	if err != nil {
		t.Fatal(err)
	}

	result, err := runner.Run(
		t.Context(),
		500*time.Millisecond,
	)
	if err != nil {
		t.Fatal(err)
	}

	metrics := result.Metrics

	if result.Phases < 2 {
		t.Fatal("insufficient workload phases")
	}

	if metrics.Successful == 0 {
		t.Fatal("no successful requests")
	}

	if metrics.Failed != 0 {
		t.Fatalf(
			"failed requests: %d",
			metrics.Failed,
		)
	}

	if metrics.Rejected != 0 {
		t.Fatalf(
			"rejected requests: %d",
			metrics.Rejected,
		)
	}

	total := metrics.Successful +
		metrics.Rejected +
		metrics.Cancelled +
		metrics.Failed

	if metrics.Requests != total {
		t.Fatal("inconsistent request counters")
	}

	if metrics.BytesSent != metrics.BytesReceived {
		t.Fatal("inconsistent byte counters")
	}

	if metrics.P50 <= 0 {
		t.Fatal("invalid latency measurements")
	}

	if metrics.P50 > metrics.P95 ||
		metrics.P95 > metrics.P99 ||
		metrics.P99 > metrics.P999 {
		t.Fatal("invalid latency percentiles")
	}

	t.Logf(
		"phases=%d requests=%d rps=%.2f p99=%s",
		result.Phases,
		metrics.Requests,
		result.RPS(),
		metrics.P99,
	)
}
