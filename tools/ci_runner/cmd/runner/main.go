package main

import (
	"context"
	"flag"
	"fmt"
	"log"
	"os"
	"os/signal"
	"path/filepath"
	"syscall"
	"time"

	"github.com/etenralpaininside/GoVim/tools/ci_runner/internal/report"
	"github.com/etenralpaininside/GoVim/tools/runner/executor"
	"github.com/etenralpaininside/GoVim/tools/runner/logging"
	"github.com/etenralpaininside/GoVim/tools/runner/output"
	"github.com/etenralpaininside/GoVim/tools/runner/pipeline"
	"github.com/etenralpaininside/GoVim/tools/runner/scheduler"
)

func main() {
	var (
		workers   int
		root      string
		artifacts string
	)

	flag.IntVar(&workers, "workers", 2, "Number of workers")
	flag.StringVar(&root, "root", ".", "Project root directory")
	flag.StringVar(&artifacts, "artifacts", "artifacts/ci", "Artifacts directory")

	flag.Parse()

	if err := run(workers, root, artifacts); err != nil {
		log.Fatal(err)
	}
}

const (
	header = "GoVim CI"
	total  = 4
)

func run(
	workers int,
	root, artifacts string,
) error {
	ctx, cancel := signal.NotifyContext(
		context.Background(),
		syscall.SIGTERM,
		syscall.SIGINT,
	)
	defer cancel()

	root, err := filepath.Abs(root)
	if err != nil {
		return fmt.Errorf(
			"resolve root path: %w",
			err,
		)
	}

	if !filepath.IsAbs(artifacts) {
		artifacts = filepath.Join(root, artifacts)
	}

	logManager, err := logging.NewLogManager(artifacts)
	if err != nil {
		return fmt.Errorf(
			"create log manager: %w",
			err,
		)
	}

	pipe, err := pipeline.NewPipeline(workers)
	if err != nil {
		return fmt.Errorf(
			"new pipeline: %w",
			err,
		)
	}

	renderer := output.NewRenderer(os.Stdout)
	renderer.Header(header)
	stages := buildStages(root, logManager, renderer)

	result, err := pipe.Run(
		ctx,
		stages,
		executor.RunTask,
	)
	if err != nil {
		err = fmt.Errorf(
			"pipeline run: %w",
			err,
		)
	}

	rep := report.Build(
		stages,
		result,
		err,
	)

	if saveErr := report.Save(
		filepath.Join(logManager.Root(), "report.json"),
		rep,
	); saveErr != nil {
		return fmt.Errorf(
			"save report: %w",
			saveErr,
		)
	}
	if result.Status == executor.Success && err == nil {
		renderer.Header("CI PASSED")
	} else {
		renderer.Header("CI FAILED")
	}

	_ = output.PrintInfo(
		os.Stdout,
		fmt.Sprintf(
			"Duration:  %s\n",
			result.Duration.Round(time.Millisecond),
		),
	)
	_ = output.PrintInfo(
		os.Stdout,
		fmt.Sprintf(
			"Artifacts: %s\n",
			logManager.Root(),
		),
	)
	renderer.Separator()

	if err != nil {
		return err
	}
	if result.Status != executor.Success {
		return fmt.Errorf(
			"CI finished with status %q",
			result.Status,
		)
	}

	return nil
}

func makeStage(
	root, name string,
	current, total int,
	logs *logging.LogManager,
	renderer *output.Renderer,
	targets ...string,
) pipeline.Stage {
	stage := pipeline.Stage{
		Name:  name,
		Tasks: make([]executor.Task, 0, len(targets)),

		Pre: func() {
			renderer.StartStage(
				name,
				current,
				total,
				targets,
			)
		},

		Post: func(sr pipeline.StageResult) {
			renderer.FinishStage()
		},

		Wrap: func(ef scheduler.ExecuteFunc) scheduler.ExecuteFunc {
			execute := logs.Wrap(name, ef)

			return func(
				ctx context.Context,
				task executor.Task,
			) (executor.Result, error) {
				renderer.StartTask(task.Name)

				result, err := execute(ctx, task)

				renderer.FinishTask(
					task.Name,
					result,
					err,
				)

				return result, err
			}
		},
	}

	for _, target := range targets {
		stage.Tasks = append(stage.Tasks, executor.Task{
			Name:    target,
			WorkDir: root,
			Command: "make",
			Args:    []string{target},
		})
	}

	return stage
}

func buildStages(
	root string,
	logs *logging.LogManager,
	renderer *output.Renderer,
) []pipeline.Stage {
	return []pipeline.Stage{
		makeStage(
			root, "dependencies", 1, total,
			logs, renderer,
			"deps-verify", "deps-check",
		),
		makeStage(
			root, "static", 2, total,
			logs, renderer,
			"fmt-check", "vet", "lint", "security",
		),
		makeStage(
			root, "testing", 3, total,
			logs, renderer,
			"test-race", "test-coverage",
		),
		makeStage(
			root, "build", 4, total,
			logs, renderer,
			"build",
		),
	}
}
