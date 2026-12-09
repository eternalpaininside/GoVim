package core_protocol

import (
	"errors"
	"testing"
)

func TestNewHeader(t *testing.T) {
	h := NewHeader(TypeRequest, 42, 256)

	if string(h.Magic[:]) != Magic {
		t.Fatal("invalid magic")
	}

	if h.Version != Version {
		t.Fatal("invalid version")
	}

	if h.Type != TypeRequest {
		t.Fatal("invalid message type")
	}

	if h.Flags != FlagNone {
		t.Fatal("invalid flags")
	}

	if h.RequestID != 42 {
		t.Fatal("invalid request ID")
	}

	if h.Length != 256 {
		t.Fatal("invalid payload length")
	}

	if err := h.Validate(); err != nil {
		t.Fatal(err)
	}
}

func TestHeader_Validate(t *testing.T) {
	tests := []struct {
		name   string
		modify func(*Header)
		want   error
	}{
		{
			name:   "valid",
			modify: func(h *Header) {},
		},
		{
			name: "invalid magic",
			modify: func(h *Header) {
				h.Magic = [4]byte{}
			},
			want: ErrInvalidMagic,
		},
		{
			name: "invalid version",
			modify: func(h *Header) {
				h.Version = 255
			},
			want: ErrUnsupportedVersion,
		},
		{
			name: "invalid type",
			modify: func(h *Header) {
				h.Type = 255
			},
			want: ErrInvalidMessageType,
		},
		{
			name: "unsupported flags",
			modify: func(h *Header) {
				h.Flags = 1
			},
			want: ErrUnsupportedFlags,
		},
		{
			name: "empty payload",
			modify: func(h *Header) {
				h.Length = 0
			},
		},
		{
			name: "maximum payload",
			modify: func(h *Header) {
				h.Length = MaxPayloadSize
			},
		},
		{
			name: "oversized payload",
			modify: func(h *Header) {
				h.Length = MaxPayloadSize + 1
			},
			want: ErrPayloadTooLarge,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			h := NewHeader(TypeRequest, 1, 128)
			tt.modify(&h)

			if err := h.Validate(); !errors.Is(err, tt.want) {
				t.Fatalf("got %v, want %v", err, tt.want)
			}
		})
	}
}
