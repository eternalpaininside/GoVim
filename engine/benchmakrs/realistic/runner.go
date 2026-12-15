package realistic

import (
	"context"
	"errors"
	"fmt"
	"runtime/trace"
	"sync"
	"sync/atomic"
	"time"
)

type WorkloadMode uint8

const (
	WorkloadRPC WorkloadMode = iota
	WorkloadEvents
	WorkloadBroadcast
	WorkloadCancellation
	WorkloadMixed
)

type Runner struct {
	config WorkloadConfig
}

type RunResult struct {
	Duration time.Duration
	Phases   uint64
	Metrics  MetricsSnapshot
	Events   EventMetricsSnapshot
	Delivery EventDeliverySnapshot
}

func NewRunner(config WorkloadConfig) (*Runner, error) {
	if err := config.Validate(); err != nil {
		return nil, err
	}

	return &Runner{
		config: config,
	}, nil
}

func (m WorkloadMode) HasEvents() bool {
	return m.HasUnicast() || m.HasBroadcast()
}

func (m WorkloadMode) HasUnicast() bool {
	return m == WorkloadEvents ||
		m == WorkloadMixed
}

func (m WorkloadMode) HasBroadcast() bool {
	return m == WorkloadBroadcast ||
		m == WorkloadMixed
}

func (m WorkloadMode) HasCancellation() bool {
	return m == WorkloadCancellation ||
		m == WorkloadMixed
}

func (r *Runner) Run(
	ctx context.Context,
	duration time.Duration,
) (RunResult, error) {
	return r.RunMode(
		ctx,
		duration,
		WorkloadRPC,
	)
}

func (r *Runner) RunMode(
	ctx context.Context,
	duration time.Duration,
	mode WorkloadMode,
) (result RunResult, err error) {
	switch mode {
	case WorkloadRPC:
	case WorkloadEvents:
		if err := r.config.ValidateEvents(); err != nil {
			return result, err
		}
	case WorkloadBroadcast:
		if err := r.config.ValidateBroadcast(); err != nil {
			return result, err
		}
	case WorkloadCancellation:
		if err := r.config.ValidateCancellation(); err != nil {
			return result, err
		}
	case WorkloadMixed:
		if err := errors.Join(
			r.config.ValidateEvents(),
			r.config.ValidateBroadcast(),
			r.config.ValidateCancellation(),
		); err != nil {
			return result, err
		}
	default:
		return result, errors.New("invalid workload mode")
	}

	if duration <= 0 {
		return result, errors.New(
			"run duration must be positive",
		)
	}

	ctx, task := trace.NewTask(
		ctx,
		"realistic-workload",
	)
	defer task.End()

	server, err := StartServer(ctx, r.config)
	if err != nil {
		return result, err
	}

	defer func() {
		err = errors.Join(err, server.Close())
	}()

	generator, err := NewWorkloadGenerator(r.config)
	if err != nil {
		return result, err
	}

	metrics := new(Metrics)

	manager := NewClientManager(
		ctx,
		server.SocketPath(),
		r.config.MaxClients,
		NewRPCWorkload(
			r.config,
			metrics,
			mode.HasCancellation(),
		),
	)

	defer func() {
		err = errors.Join(err, manager.Close())
	}()
	var eventMetrics *EventMetrics
	var eventTracker *EventDeliveryTracker

	if mode.HasEvents() {
		eventMetrics = &EventMetrics{}
		eventTracker = NewEventDeliveryTracker()

		err := manager.SetEventHandlerFactory(
			func(clientID uint64) EventHandler {
				return NewEventHandler(
					eventMetrics,
					eventTracker,
					clientID,
				)
			},
		)
		if err != nil {
			return result, err
		}
	}

	startedAt := time.Now()

	runCtx, cancel := context.WithTimeout(
		ctx,
		duration,
	)
	defer cancel()

	var eventWG sync.WaitGroup
	var eventSequence atomic.Uint64

	if mode.HasEvents() {
		startEventWorkload := func(eventMode EventMode) {
			workload := NewEventWorkload(
				r.config,
				server,
				eventMetrics,
				eventTracker,
				eventMode,
				&eventSequence,
			)

			eventWG.Go(func() {
				workload.Run(runCtx)
			})
		}

		if mode.HasUnicast() {
			startEventWorkload(EventUnicast)
		}

		if mode.HasBroadcast() {
			startEventWorkload(EventBroadcast)
		}
	}
	result.Phases, err = r.runPhases(
		runCtx,
		manager,
		generator,
	)

	result.Duration = time.Since(startedAt)

	cancel()
	eventWG.Wait()

	if closeErr := manager.Close(); closeErr != nil {
		err = errors.Join(err, closeErr)
	}

	result.Metrics = metrics.Snapshot()
	if eventMetrics != nil {
		result.Events = eventMetrics.Snapshot()
		result.Delivery = eventTracker.Snapshot()
	}

	if ctx.Err() != nil {
		err = errors.Join(err, ctx.Err())
	}

	return result, err
}

func (r *Runner) runPhases(
	ctx context.Context,
	manager *ClientManager,
	generator *WorkloadGenerator,
) (uint64, error) {
	var phases uint64

	for ctx.Err() == nil {
		phase := generator.NextPhase()

		region := trace.StartRegion(
			ctx,
			"workload-phase",
		)

		trace.Logf(
			ctx,
			"workload",
			"phase=%d clients=%d duration=%s",
			phases+1,
			phase.Clients,
			phase.Duration,
		)

		err := r.runPhase(ctx, manager, phase)

		region.End()

		if err != nil {
			return phases, err
		}

		phases++
	}

	return phases, nil
}

func (r *Runner) runPhase(
	ctx context.Context,
	manager *ClientManager,
	phase WorkloadPhase,
) error {
	region := trace.StartRegion(
		ctx,
		"resize-clients",
	)

	err := manager.Resize(phase.Clients)

	region.End()

	if err != nil {
		return fmt.Errorf(
			"resize clients to %d: %w",
			phase.Clients,
			err,
		)
	}

	timer := time.NewTimer(phase.Duration)
	defer timer.Stop()

	select {
	case <-ctx.Done():
	case <-timer.C:
	}

	return nil
}

func (r RunResult) RPS() float64 {
	if r.Duration <= 0 {
		return 0
	}

	return float64(r.Metrics.Successful) /
		r.Duration.Seconds()
}

func (r RunResult) Throughput() float64 {
	if r.Duration <= 0 {
		return 0
	}

	total := r.Metrics.BytesSent +
		r.Metrics.BytesReceived

	return float64(total) /
		r.Duration.Seconds()
}

func (r RunResult) SuccessRate() float64 {
	if r.Metrics.Requests == 0 {
		return 0
	}

	return float64(r.Metrics.Successful) /
		float64(r.Metrics.Requests) * 100
}

func (r RunResult) EPS() float64 {
	if r.Duration <= 0 {
		return 0
	}

	return float64(r.Events.Received) /
		r.Duration.Seconds()
}

func (r RunResult) EventThroughput() float64 {
	if r.Duration <= 0 {
		return 0
	}

	return float64(r.Events.BytesReceived) /
		r.Duration.Seconds()
}

func (r RunResult) EventSendRate() float64 {
	if r.Duration <= 0 {
		return 0
	}

	return float64(r.Events.Sent) /
		r.Duration.Seconds()
}

func (r RunResult) EventFanout() float64 {
	if r.Events.Attempted == 0 {
		return 0
	}

	return float64(r.Events.Received) /
		float64(r.Events.Attempted)
}
