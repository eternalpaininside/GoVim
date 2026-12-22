package output

import (
	"fmt"
	"io"
	"os"
	"strings"
	"sync"
	"time"

	"github.com/etenralpaininside/GoVim/tools/runner/executor"
	"golang.org/x/term"
)

const (
	refreshInterval = 80 * time.Millisecond
	maxWidth        = 80
	defaultWidth    = 56
)

var spinnerFrames = []rune{
	'⠋', '⠙', '⠹', '⠸', '⠼',
	'⠴', '⠦', '⠧', '⠇', '⠏',
}

type taskState struct {
	name      string
	status    executor.Status
	running   bool
	startedAt time.Time
	duration  time.Duration
}

type Renderer struct {
	mu          sync.Mutex
	writer      io.Writer
	interactive bool
	width       int

	tasks   []taskState
	indexes map[string]int

	frame int
	lines int

	stop chan struct{}
	done chan struct{}
}

func NewRenderer(w io.Writer) *Renderer {
	r := &Renderer{
		writer: w,
		width:  defaultWidth,
	}

	if file, ok := w.(*os.File); ok {
		fd := int(file.Fd())

		r.interactive = term.IsTerminal(fd)

		if width, _, err := term.GetSize(fd); err == nil {
			r.width = min(width, maxWidth)
		}
	}

	if r.width < 40 {
		r.interactive = false
	}

	return r
}

func (r *Renderer) Header(title string) {
	r.mu.Lock()
	defer r.mu.Unlock()

	remaining := r.width - len([]rune(title)) - 2

	if remaining < 0 {
		_, _ = fmt.Fprintln(r.writer, title)
		return
	}

	left := remaining / 2
	right := remaining - left

	_, _ = fmt.Fprintf(
		r.writer,
		"%s %s %s\n",
		strings.Repeat("=", left),
		title,
		strings.Repeat("=", right),
	)
}

func (r *Renderer) Separator() {
	r.mu.Lock()
	defer r.mu.Unlock()

	_, _ = fmt.Fprintln(
		r.writer,
		strings.Repeat("─", r.width),
	)
}

func (r *Renderer) StartStage(
	name string,
	current, total int,
	targets []string,
) {
	r.mu.Lock()
	defer r.mu.Unlock()

	r.tasks = make([]taskState, len(targets))
	r.indexes = make(map[string]int, len(targets))

	r.frame = 0
	r.lines = 0

	for i, target := range targets {
		r.tasks[i] = taskState{
			name:   target,
			status: executor.NotStarted,
		}

		r.indexes[target] = i
	}

	_, _ = fmt.Fprintf(
		r.writer,
		"[%d/%d] %s\n",
		current,
		total,
		name,
	)

	if !r.interactive {
		return
	}

	r.stop = make(chan struct{})
	r.done = make(chan struct{})

	r.renderLocked()

	go r.loop(r.stop, r.done)
}

func (r *Renderer) StartTask(name string) {
	r.mu.Lock()
	defer r.mu.Unlock()

	index, ok := r.indexes[name]
	if !ok {
		return
	}

	task := &r.tasks[index]

	task.running = true
	task.startedAt = time.Now()

	if r.interactive {
		r.renderLocked()
	} else {
		_, _ = fmt.Fprintf(
			r.writer,
			"  → %s: running\n",
			name,
		)
	}
}

func (r *Renderer) FinishTask(
	name string,
	result executor.Result,
	err error,
) {
	r.mu.Lock()
	defer r.mu.Unlock()

	index, ok := r.indexes[name]
	if !ok {
		return
	}

	task := &r.tasks[index]

	task.running = false
	task.status = result.Status
	task.duration = result.Duration

	if err != nil {
		task.status = executor.ExecutionError
	}

	if r.interactive {
		r.renderLocked()
	} else {
		_, _ = fmt.Fprintln(
			r.writer,
			r.formatTask(*task),
		)
	}
}

func (r *Renderer) FinishStage() {
	if r.interactive && r.stop != nil {
		close(r.stop)
		<-r.done
	}

	r.mu.Lock()
	defer r.mu.Unlock()

	if r.interactive {
		r.renderLocked()
	} else {
		for _, task := range r.tasks {
			if task.status == executor.NotStarted {
				_, _ = fmt.Fprintln(
					r.writer,
					r.formatTask(task),
				)
			}
		}
	}

	_, _ = fmt.Fprintln(r.writer)

	r.stop = nil
	r.done = nil
	r.lines = 0
	r.tasks = nil
	r.indexes = nil
}

func (r *Renderer) loop(
	stop <-chan struct{},
	done chan<- struct{},
) {
	defer close(done)

	ticker := time.NewTicker(refreshInterval)
	defer ticker.Stop()

	for {
		select {
		case <-stop:
			return

		case <-ticker.C:
			r.mu.Lock()

			r.frame = (r.frame + 1) % len(spinnerFrames)
			r.renderLocked()

			r.mu.Unlock()
		}
	}
}

func (r *Renderer) updateWidth() {
	file, ok := r.writer.(*os.File)
	if !ok {
		return
	}

	width, _, err := term.GetSize(int(file.Fd()))
	if err != nil || width <= 0 {
		return
	}

	r.width = min(width, maxWidth)
}

func (r *Renderer) renderLocked() {
	r.updateWidth()

	var buffer strings.Builder

	if r.lines > 0 {
		_, _ = fmt.Fprintf(
			&buffer,
			"\033[%dA",
			r.lines,
		)
	}

	for _, task := range r.tasks {
		buffer.WriteString("\r\033[2K")

		var color Color

		switch {
		case task.running:
			color = Cyan

		case task.status == executor.Success:
			color = Green

		case task.status == executor.Failed,
			task.status == executor.ExecutionError:
			color = Red

		case task.status == executor.Cancelled,
			task.status == executor.TimedOut:
			color = Yellow

		default:
			color = Reset
		}

		buffer.WriteString(
			formatColored(
				r.writer,
				color,
				"",
				r.formatTask(task),
			),
		)

		buffer.WriteByte('\n')
	}

	_, _ = io.WriteString(r.writer, buffer.String())

	r.lines = len(r.tasks)
}

func (r *Renderer) formatTask(task taskState) string {
	var icon, duration string

	switch {
	case task.running:
		icon = string(spinnerFrames[r.frame])
		duration = fmt.Sprintf(
			"%.1fs",
			time.Since(task.startedAt).Seconds(),
		)

	case task.status == executor.Success:
		icon = "✓"
		duration = task.duration.Round(time.Millisecond).String()

	case task.status == executor.Failed,
		task.status == executor.ExecutionError:
		icon = "✗"
		duration = task.duration.Round(time.Millisecond).String()

	case task.status == executor.Cancelled:
		icon = "!"
		duration = "cancelled"

	case task.status == executor.TimedOut:
		icon = "!"
		duration = "timeout"

	default:
		icon = "○"
		duration = "pending"
	}

	nameWidth := max(1, r.width-16)

	name := []rune(task.name)
	if len(name) > nameWidth {
		name = name[:nameWidth]
	}

	return fmt.Sprintf(
		"  %s %-*s %10s",
		icon,
		nameWidth,
		string(name),
		duration,
	)
}
