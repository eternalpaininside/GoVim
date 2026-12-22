package report

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"

	"github.com/etenralpaininside/GoVim/tools/runner/pipeline"
)

type Report struct {
	Error    string        `json:"error"`
	Status   string        `json:"status"`
	Duration int64         `json:"duration_ms"`
	Stages   []StageReport `json:"stages"`
}

type StageReport struct {
	Name     string       `json:"name"`
	Status   string       `json:"status"`
	Duration int64        `json:"duration_ms"`
	Error    string       `json:"error"`
	Tasks    []TaskReport `json:"tasks"`
}

type TaskReport struct {
	Name     string `json:"name"`
	Status   string `json:"status"`
	Code     int    `json:"exit_code"`
	Duration int64  `json:"duration_ms"`
	File     string `json:"log_file,omitempty"`
	Error    string `json:"error,omitempty"`
}

func Build(
	stages []pipeline.Stage,
	result pipeline.PipelineResult,
	runErr error,
) Report {
	report := Report{
		Status:   result.Status.String(),
		Duration: result.Duration.Milliseconds(),
		Stages:   make([]StageReport, 0, len(stages)),
	}

	if runErr != nil {
		report.Error = runErr.Error()
	}

	for i, stageResult := range result.StageResults {
		stage := stages[i]
		stageReport := StageReport{
			Name:     stage.Name,
			Status:   stageResult.Status.String(),
			Duration: stageResult.Duration.Milliseconds(),
			Tasks:    make([]TaskReport, 0, len(stage.Tasks)),
		}

		if stageResult.Err != nil {
			stageReport.Error = stageResult.Err.Error()
		}

		for j, taskResult := range stageResult.TaskResults {
			task := stage.Tasks[j]
			taskReport := TaskReport{
				Name:     task.Name,
				Status:   taskResult.Result.Status.String(),
				Code:     taskResult.Result.ExitCode,
				Duration: taskResult.Result.Duration.Milliseconds(),
				File: filepath.Join(
					stage.Name,
					fmt.Sprintf("%s.log", task.Name),
				),
			}

			stageReport.Tasks = append(stageReport.Tasks, taskReport)
		}

		report.Stages = append(report.Stages, stageReport)
	}

	return report
}

func Save(path string, report Report) error {
	file, err := os.Create(path)
	if err != nil {
		return fmt.Errorf(
			"open file: %w",
			err,
		)
	}

	encoder := json.NewEncoder(file)
	encoder.SetIndent("\n", "")
	if err := encoder.Encode(report); err != nil {
		return fmt.Errorf(
			"encode report: %w",
			err,
		)
	}

	return nil
}
