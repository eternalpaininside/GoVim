package realistic

import (
	"context"
	"math/rand"
	"runtime/trace"
	"slices"
	"sync/atomic"
	"time"

	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
)

type EventMode uint8

const (
	EventUnicast EventMode = iota
	EventBroadcast
)

type EventWorkload struct {
	config    WorkloadConfig
	server    *Server
	metrics   *EventMetrics
	rng       *rand.Rand
	generator *PayloadGenerator
	tracker   *EventDeliveryTracker

	mode     EventMode
	buffer   []byte
	sequence *atomic.Uint64
}

func NewEventWorkload(
	config WorkloadConfig,
	server *Server,
	metrics *EventMetrics,
	tracker *EventDeliveryTracker,
	mode EventMode,
	sequence *atomic.Uint64,
) *EventWorkload {
	seed := config.Seed + 100_003 + int64(mode)*100_009

	return &EventWorkload{
		config:    config,
		server:    server,
		metrics:   metrics,
		rng:       rand.New(rand.NewSource(seed)),
		generator: NewPayloadGenerator(seed + 1),
		tracker:   tracker,
		mode:      mode,
		buffer:    make([]byte, MaxPayloadSize),
		sequence:  sequence,
	}
}

func (w *EventWorkload) nextInterval() time.Duration {
	minInterval := w.config.MinEventInterval
	maxInterval := w.config.MaxEventInterval

	if w.mode == EventBroadcast {
		minInterval = w.config.MinBroadcastInterval
		maxInterval = w.config.MaxBroadcastInterval
	}

	return minInterval + time.Duration(
		w.rng.Int63n(
			int64(maxInterval-minInterval)+1,
		),
	)
}

func (w *EventWorkload) send(ctx context.Context) {
	ids := w.server.server.ConnectionIDs()

	if len(ids) == 0 {
		return
	}

	payload := w.buffer[:w.generator.NextSize()]

	sequenceID := w.sequence.Add(1)

	if err := encodeEventHeader(
		payload,
		sequenceID,
		time.Now(),
	); err != nil {
		return
	}

	event := rpc.Event{
		ID:      WorkloadEventID,
		Payload: payload,
	}

	w.tracker.RecordAttempt(sequenceID)
	w.metrics.RecordAttempt()

	var err error

	switch w.mode {
	case EventUnicast:
		slices.Sort(ids)

		connectionID := ids[w.rng.Intn(len(ids))]

		region := trace.StartRegion(ctx, "send-event")

		err = w.server.server.SendEvent(
			ctx,
			connectionID,
			event,
		)

		region.End()

	case EventBroadcast:
		region := trace.StartRegion(ctx, "broadcast-event")

		err = w.server.server.Broadcast(ctx, event)

		region.End()
	}

	w.metrics.RecordSend(err)

	if err == nil {
		w.tracker.RecordSent(sequenceID)
	}
}

func (w *EventWorkload) Run(
	ctx context.Context,
) {
	timer := time.NewTimer(w.nextInterval())
	defer timer.Stop()

	for {
		select {
		case <-ctx.Done():
			return

		case <-timer.C:
			if ctx.Err() != nil {
				return
			}

			w.send(ctx)

			timer.Reset(w.nextInterval())
		}
	}
}
