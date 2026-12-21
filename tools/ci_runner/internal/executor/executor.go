package executor

import (
	"context"
	"errors"
	"fmt"
	"io"
	"os/exec"
	"time"
)

type Task struct {
	Name    string
	WorkDir string
	Command string
	Args    []string

	Stderr io.Writer
	Stdout io.Writer
}

type Status uint8

const (
	Success Status = iota + 1
	Failed
	ExecutionError
	Cancelled
	TimedOut
	NotStarted
)

func (s Status) String() string {
	switch s {
	case Success:
		return "success"
	case Failed:
		return "failed"
	case ExecutionError:
		return "execution error"
	case Cancelled:
		return "cancelled"
	case TimedOut:
		return "timed out"
	case NotStarted:
		return "not started"
	default:
		return "unknown"
	}
}

type Result struct {
	ExitCode int
	Duration time.Duration
	Status   Status
}

func RunTask(
	ctx context.Context,
	task Task,
) (Result, error) {
	start := time.Now()
	cmd := exec.CommandContext(
		ctx,
		task.Command,
		task.Args...,
	)
	cmd.Stdout = task.Stdout
	cmd.Stderr = task.Stderr
	cmd.Dir = task.WorkDir

	err := cmd.Run()
	result := Result{
		Duration: time.Since(start),
		Status:   Success,
	}

	if err != nil {
		var exitErr *exec.ExitError
		switch {
		case errors.Is(ctx.Err(), context.Canceled):
			result.ExitCode = -1
			result.Status = Cancelled

		case errors.Is(ctx.Err(), context.DeadlineExceeded):
			result.ExitCode = -1
			result.Status = TimedOut

		case errors.As(err, &exitErr):
			result.ExitCode = exitErr.ExitCode()
			result.Status = Failed

		default:
			result.ExitCode = -1
			result.Status = ExecutionError

			return result, fmt.Errorf(
				"command run: %w",
				err,
			)
		}
	}

	return result, nil
}
