package pipeline

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/etenralpaininside/GoVim/tools/runner/executor"
	"github.com/etenralpaininside/GoVim/tools/runner/scheduler"
)

type Stage struct {
	Name  string
	Tasks []executor.Task
	Pre   func()
	Post  func(s StageResult)
	Wrap  func(scheduler.ExecuteFunc) scheduler.ExecuteFunc
}

func (s Stage) Validate() error {
	if strings.TrimSpace(s.Name) == "" {
		return errors.New(
			"stage name must not be empty",
		)
	}

	if len(s.Tasks) == 0 {
		return errors.New(
			"task list must not be empty",
		)
	}

	return nil
}

type StageResult struct {
	Name        string
	Status      executor.Status
	Duration    time.Duration
	TaskResults []scheduler.TaskResult
	Err         error
}

func (s StageResult) IsSuccess() bool {
	if s.Err != nil {
		return false
	}

	for _, result := range s.TaskResults {
		if result.Result.Status != executor.Success {
			return false
		}
	}

	return true
}

type Pipeline struct {
	Workers int
}

type PipelineResult struct {
	Status       executor.Status
	Duration     time.Duration
	StageResults []StageResult
}

func (p *PipelineResult) addStage(s StageResult) {
	p.StageResults = append(p.StageResults, s)
}

func NewPipeline(workers int) (*Pipeline, error) {
	if workers <= 0 {
		return nil, fmt.Errorf(
			"workers must be positive: %d",
			workers,
		)
	}

	return &Pipeline{
		Workers: workers,
	}, nil
}

func (p *Pipeline) Run(
	ctx context.Context,
	stages []Stage,
	execute scheduler.ExecuteFunc,
) (PipelineResult, error) {
	result := PipelineResult{
		Status:       executor.NotStarted,
		StageResults: make([]StageResult, 0, len(stages)),
	}

	for _, stage := range stages {
		if err := stage.Validate(); err != nil {
			return result, fmt.Errorf(
				"validate stage %q: %w",
				stage.Name,
				err,
			)
		}
	}

	start := time.Now()
	nextStageIndex := len(stages)
	result.Status = executor.Success

	var pipelineErr error

	for i, stage := range stages {
		if err := ctx.Err(); err != nil {
			nextStageIndex = i
			pipelineErr = err

			switch {
			case errors.Is(err, context.Canceled):
				result.Status = executor.Cancelled

			case errors.Is(err, context.DeadlineExceeded):
				result.Status = executor.TimedOut
			}

			break
		}

		stageStart := time.Now()

		stageResult := StageResult{
			Name: stage.Name,
		}

		stageExecute := execute
		if stage.Wrap != nil {
			stageExecute = stage.Wrap(execute)
		}

		sched, err := scheduler.NewScheduler(
			p.Workers,
			stageExecute,
		)
		if err != nil {
			return result, fmt.Errorf(
				"create new scheduler: %w",
				err,
			)
		}

		if stage.Pre != nil {
			stage.Pre()
		}

		taskResults, err := sched.Run(ctx, stage.Tasks)

		stageResult.TaskResults = taskResults
		stageResult.Duration = time.Since(stageStart)

		if err != nil {
			stageResult.Err = fmt.Errorf(
				"stage %q: %w",
				stage.Name,
				err,
			)
		}

		switch {
		case stageResult.IsSuccess():
			stageResult.Status = executor.Success

		case errors.Is(ctx.Err(), context.DeadlineExceeded):
			stageResult.Status = executor.TimedOut

		case errors.Is(ctx.Err(), context.Canceled):
			stageResult.Status = executor.Cancelled

		case stageResult.Err != nil:
			stageResult.Status = executor.ExecutionError

		default:
			stageResult.Status = executor.Failed
		}

		result.addStage(stageResult)

		if stage.Post != nil {
			stage.Post(stageResult)
		}

		if stageResult.Status != executor.Success {
			nextStageIndex = i + 1
			result.Status = stageResult.Status
			pipelineErr = stageResult.Err

			if pipelineErr == nil {
				pipelineErr = ctx.Err()
			}

			break
		}
	}

	for i := nextStageIndex; i < len(stages); i++ {
		stage := stages[i]

		stageResult := StageResult{
			Name:   stage.Name,
			Status: executor.NotStarted,
			TaskResults: make(
				[]scheduler.TaskResult,
				0,
				len(stage.Tasks),
			),
		}

		for j := range stage.Tasks {
			stageResult.TaskResults = append(
				stageResult.TaskResults,
				scheduler.TaskResult{
					Index: j,
					Result: executor.Result{
						Status:   executor.NotStarted,
						ExitCode: -1,
					},
				},
			)
		}

		result.addStage(stageResult)
	}

	result.Duration = time.Since(start)

	return result, pipelineErr
}
