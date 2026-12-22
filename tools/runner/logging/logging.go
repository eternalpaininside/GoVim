package logging

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"time"

	"github.com/etenralpaininside/GoVim/tools/runner/executor"
	"github.com/etenralpaininside/GoVim/tools/runner/scheduler"
)

type LogManager struct {
	root string
}

func NewLogManager(
	root string,
) (*LogManager, error) {
	if err := os.MkdirAll(
		root, 0o0755,
	); err != nil {
		return nil, fmt.Errorf(
			"make dir all: %w",
			err,
		)
	}

	runDir, err := os.MkdirTemp(
		root,
		time.Now().Format("2006-01-02_15-04-05")+"-",
	)
	if err != nil {
		return nil, fmt.Errorf(
			"make temp dir: %w",
			err,
		)
	}

	return &LogManager{
		root: runDir,
	}, nil
}

func (m *LogManager) Root() string {
	return m.root
}

func (m *LogManager) OpenTaskLog(
	stage, task string,
) (*os.File, error) {
	if err := m.validateName(stage); err != nil {
		return nil, err
	}
	if err := m.validateName(task); err != nil {
		return nil, err
	}

	stageDir := filepath.Join(m.root, stage)
	if err := os.MkdirAll(
		stageDir, 0o0755,
	); err != nil {
		return nil, fmt.Errorf(
			"mk dir all: %w",
			err,
		)
	}

	file, err := os.OpenFile(
		filepath.Join(
			stageDir,
			fmt.Sprintf("%s.log", task),
		),
		os.O_CREATE|os.O_EXCL|os.O_WRONLY,
		0o0644,
	)
	if err != nil {
		return nil, fmt.Errorf(
			"open file: %w",
			err,
		)
	}

	return file, nil
}

func (m *LogManager) validateName(name string) error {
	if !filepath.IsLocal(name) ||
		filepath.Base(name) != name ||
		name == "." {
		return fmt.Errorf(
			"invalid name: %q",
			name,
		)
	}

	return nil
}

func (m *LogManager) Wrap(
	stage string,
	execute scheduler.ExecuteFunc,
) scheduler.ExecuteFunc {
	return func(
		ctx context.Context,
		task executor.Task,
	) (executor.Result, error) {
		file, err := m.OpenTaskLog(stage, task.Name)
		if err != nil {
			return executor.Result{
				Status:   executor.ExecutionError,
				ExitCode: -1,
			}, fmt.Errorf(
				"open log file: %w",
				err,
			)
		}

		task.Stdout = file
		task.Stderr = file

		result, execErr := execute(ctx, task)

		closeErr := file.Close()
		if closeErr != nil {
			closeErr = fmt.Errorf(
				"close log file: %w",
				closeErr,
			)
		}

		return result, errors.Join(
			execErr,
			closeErr,
		)
	}
}
