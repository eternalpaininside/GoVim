package realistic

import (
	"bytes"
	"context"
	"errors"
	"math/rand"
	"sync"
	"time"

	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
)

var ErrPayloadMismatch = errors.New(
	"response payload mismatch",
)

func NewRPCWorkload(
	config WorkloadConfig,
	metrics *Metrics,
	cancellation bool,
) ClientWorkload {
	return func(
		ctx context.Context,
		id uint64,
		client *Client,
	) {
		seed := config.Seed + int64(id)*1009

		rng := rand.New(rand.NewSource(seed))

		workers := config.MinInFlight + rng.Intn(
			config.MaxInFlight-config.MinInFlight+1,
		)

		var wg sync.WaitGroup

		for worker := range workers {
			wg.Go(func() {
				runRPCWorker(
					ctx,
					client,
					metrics,
					seed+int64(worker)+1,
					config,
					cancellation,
				)
			})
		}

		wg.Wait()
	}
}

func runRPCWorker(
	ctx context.Context,
	client *Client,
	metrics *Metrics,
	seed int64,
	config WorkloadConfig,
	cancellation bool,
) {
	generator := NewPayloadGenerator(seed)

	buffer := make([]byte, MaxPayloadSize)

	rng := rand.New(rand.NewSource(seed + 100_019))
	for i := range buffer {
		buffer[i] = byte((int64(i) + seed) % 251)
	}

	for {
		select {
		case <-ctx.Done():
			return

		case <-client.Done():
			return

		default:
		}

		payload := buffer[:generator.NextSize()]

		method := EchoMethod
		requestCtx := ctx

		var cancel context.CancelFunc

		if cancellation {
			value := rng.Float64()

			switch {
			case value < config.CancellationRate:
				method = DelayedEchoMethod

				delay := config.MinCancelDelay +
					time.Duration(rng.Int63n(
						int64(config.MaxCancelDelay-
							config.MinCancelDelay)+1,
					))

				requestCtx, cancel = context.WithTimeout(
					ctx,
					delay,
				)

			case value < config.CancellationRate+
				config.DelayedCallRate:

				method = DelayedEchoMethod
			}
		}

		result, err := client.Call(
			requestCtx,
			method,
			payload,
		)

		if cancel != nil {
			cancel()
		}

		// Не учитываем ошибки, вызванные
		// штатным удалением клиента.
		if ctx.Err() != nil {
			return
		}

		if err == nil &&
			result.status == rpc.StatusOK &&
			!bytes.Equal(result.payload, payload) {
			metrics.Record(
				result,
				ErrPayloadMismatch,
				len(payload),
			)

			client.shutdown(ErrPayloadMismatch)
			return
		}

		metrics.Record(
			result,
			err,
			len(payload),
		)

		if err != nil {
			if errors.Is(err, context.Canceled) ||
				errors.Is(err, context.DeadlineExceeded) {
				continue
			}

			client.shutdown(err)
			return
		}
	}
}
