package output

import (
	"fmt"
	"io"
	"os"

	"golang.org/x/term"
)

type Color string

const (
	Reset  Color = "\033[0m"
	Red    Color = "\033[31m"
	Green  Color = "\033[32m"
	Yellow Color = "\033[33m"
	Cyan   Color = "\033[36m"
)

func PrintHeader(w io.Writer, header string) error {
	_, err := fmt.Fprintf(
		w,
		"======== %s ========\n",
		header,
	)

	return err
}

type Stage struct {
	Current int
	Total   int
	Name    string
}

func PrintStage(w io.Writer, s Stage) error {
	_, err := fmt.Fprintf(
		w,
		"%s [%d/%d]\n",
		s.Name,
		s.Current,
		s.Total,
	)

	return err
}

func PrintSeparator(w io.Writer) error {
	if _, err := fmt.Fprintln(
		w, "────────────────────",
	); err != nil {
		return err
	}

	return nil
}

func PrintColored(
	w io.Writer,
	color Color,
	icon string,
	message string,
) error {
	_, err := fmt.Fprintln(
		w,
		formatColored(w, color, icon, message),
	)

	return err
}

func formatColored(
	w io.Writer,
	color Color,
	icon string,
	message string,
) string {
	if supportsColor(w) {
		message = string(color) + message + string(Reset)
	}

	if icon == "" {
		return message
	}

	return icon + " " + message
}

func supportsColor(w io.Writer) bool {
	file, ok := w.(*os.File)
	if !ok {
		return false
	}

	return os.Getenv("NO_COLOR") == "" &&
		term.IsTerminal(int(file.Fd()))
}

func PrintInfo(w io.Writer, message string) error {
	if err := PrintColored(
		w,
		Cyan,
		"  ➡",
		message,
	); err != nil {
		return fmt.Errorf(
			"print colored: %w",
			err,
		)
	}
	return nil
}

func PrintSuccess(w io.Writer, message string) error {
	return PrintColored(w, Green, "  ✅", message)
}

func PrintError(w io.Writer, message string) error {
	return PrintColored(w, Red, "  ❌", message)
}

func PrintWarning(w io.Writer, message string) error {
	return PrintColored(w, Yellow, "  ⚠️", message)
}
