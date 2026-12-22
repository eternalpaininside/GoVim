package scheduler

import (
	"context"
	"errors"
	"fmt"
	"sync"

	"github.com/etenralpaininside/GoVim/tools/runner/executor"
)

type ExecuteFunc func(
	ctx context.Context,
	task executor.Task,
) (executor.Result, error)

type Scheduler struct {
	workers int
	execute ExecuteFunc
}

type TaskResult struct {
	Index  int
	Result executor.Result
	Err    error
}

// NewScheduler creates a new Scheduler.
func NewScheduler(
	workers int,
	execute ExecuteFunc,
) (*Scheduler, error) {
	if workers <= 0 {
		return nil, errors.New(
			"workers limit must be positive",
		)
	}
	if execute == nil {
		return nil, errors.New(
			"execute func must be non-nil",
		)
	}

	return &Scheduler{
		workers: workers,
		execute: execute,
	}, nil
}

func (s *Scheduler) Run(
	ctx context.Context,
	tasks []executor.Task,
) ([]TaskResult, error) {
	results := make([]TaskResult, len(tasks))
	resultCh := make(chan TaskResult, len(tasks))
	semaphore := make(chan struct{}, s.workers)

	var wg sync.WaitGroup

	for i, task := range tasks {
		select {
		case <-ctx.Done():
			resultCh <- TaskResult{
				Index: i,
				Result: executor.Result{
					Status:   executor.NotStarted,
					ExitCode: -1,
				},
				Err: ctx.Err(),
			}
			continue
		case semaphore <- struct{}{}:
		}

		wg.Go(func() {
			defer func() {
				<-semaphore
			}()

			if ctx.Err() != nil {
				resultCh <- TaskResult{
					Index: i,
					Result: executor.Result{
						Status:   executor.NotStarted,
						ExitCode: -1,
					},
					Err: ctx.Err(),
				}
				return
			}

			result, err := s.execute(ctx, task)

			resultCh <- TaskResult{
				Index:  i,
				Result: result,
				Err:    err,
			}
		})
	}

	go func() {
		wg.Wait()
		close(resultCh)
		close(semaphore)
	}()

	var err error
	for result := range resultCh {
		index := result.Index
		results[index] = result

		if result.Err != nil {
			err = errors.Join(
				err,
				fmt.Errorf(
					"task %s: %w",
					tasks[index].Name,
					result.Err,
				),
			)
		}
	}

	return results, err
}
