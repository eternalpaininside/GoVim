package output

import (
	"bytes"
	"testing"
)

func TestPrintSuccess(t *testing.T) {
	tests := []struct {
		name    string
		message string
		wantW   string
		wantErr bool
	}{
		{
			"empty", "", "  ✅ \n", false,
		},
		{
			"one symbol", "1", "  ✅ 1\n", false,
		},
		{
			"one word", "Dependencies", "  ✅ Dependencies\n", false,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			w := &bytes.Buffer{}

			if err := PrintSuccess(
				w, tt.message,
			); (err != nil) != tt.wantErr {
				t.Fatalf(
					"PrintSuccess() error = %v, wantErr %v",
					err,
					tt.wantErr,
				)
			}
			if tt.wantErr {
				return
			}
			if gotW := w.String(); gotW != tt.wantW {
				t.Errorf(
					"PrintSuccess() = %v, want %v",
					gotW,
					tt.wantW,
				)
			}
		})
	}
}

func TestPrintError(t *testing.T) {
	tests := []struct {
		name    string
		message string
		wantW   string
		wantErr bool
	}{
		{
			"empty", "", "  ❌ \n", false,
		},
		{
			"one symbol", "1", "  ❌ 1\n", false,
		},
		{
			"one word", "Dependencies", "  ❌ Dependencies\n", false,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			w := &bytes.Buffer{}
			if err := PrintError(
				w, tt.message,
			); (err != nil) != tt.wantErr {
				t.Fatalf(
					"PrintError() error = %v, wantErr %v",
					err,
					tt.wantErr,
				)
			}
			if tt.wantErr {
				return
			}
			if gotW := w.String(); gotW != tt.wantW {
				t.Errorf(
					"PrintError() = %v, want %v",
					gotW,
					tt.wantW,
				)
			}
		})
	}
}

func TestPrintWarning(t *testing.T) {
	tests := []struct {
		name    string
		message string
		wantW   string
		wantErr bool
	}{
		{
			"empty", "", "  ⚠️ \n", false,
		},
		{
			"one symbol", "1", "  ⚠️ 1\n", false,
		},
		{
			"one word", "Dependencies", "  ⚠️ Dependencies\n", false,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			w := &bytes.Buffer{}
			if err := PrintWarning(
				w, tt.message,
			); (err != nil) != tt.wantErr {
				t.Fatalf(
					"PrintError() error = %v, wantErr %v",
					err,
					tt.wantErr,
				)
			}
			if tt.wantErr {
				return
			}
			if gotW := w.String(); gotW != tt.wantW {
				t.Errorf(
					"PrintError() = %v, want %v",
					gotW,
					tt.wantW,
				)
			}
		})
	}
}
