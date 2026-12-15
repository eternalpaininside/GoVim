package core_protocol

import (
	"bytes"
	"errors"
	"io"
	"testing"
)

func TestHeaderCodec(t *testing.T) {
	original := NewHeader(TypeRequest, 42, 256)

	var buf [HeaderSize]byte

	if err := EncodeHeader(buf[:], original); err != nil {
		t.Fatal(err)
	}

	decoded, err := DecodeHeader(buf[:])
	if err != nil {
		t.Fatal(err)
	}

	if original != decoded {
		t.Fatalf("got %+v, want %+v", decoded, original)
	}
}

func TestHeaderBinaryFormat(t *testing.T) {
	h := NewHeader(TypeRequest, 42, 256)

	var buf [HeaderSize]byte

	if err := EncodeHeader(buf[:], h); err != nil {
		t.Fatal(err)
	}

	expected := []byte{
		0x47, 0x4F, 0x56, 0x4D, // Magic
		0x01,       // Version
		0x01,       // TypeRequest
		0x00, 0x00, // Flags
		0x00, 0x00, 0x00, 0x2A, // RequestID
		0x00, 0x00, 0x01, 0x00, // Length
	}

	if !bytes.Equal(buf[:], expected) {
		t.Fatalf("got %x, want %x", buf, expected)
	}
}

func TestMessageCodec(t *testing.T) {
	original, err := NewMessage(
		TypeRequest,
		42,
		[]byte(`{"method":"engine.health"}`),
	)
	if err != nil {
		t.Fatal(err)
	}

	buf := make([]byte, HeaderSize+len(original.Payload))

	n, err := EncodeMessage(buf, original)
	if err != nil {
		t.Fatal(err)
	}

	if n != len(buf) {
		t.Fatalf("invalid encoded size: %d", n)
	}

	decoded, err := DecodeMessage(buf)
	if err != nil {
		t.Fatal(err)
	}

	if decoded.Header != original.Header {
		t.Fatal("header mismatch")
	}

	if !bytes.Equal(decoded.Payload, original.Payload) {
		t.Fatal("payload mismatch")
	}
}

func TestStreamCodec(t *testing.T) {
	original, err := NewMessage(
		TypeRequest,
		42,
		[]byte("hello"),
	)
	if err != nil {
		t.Fatal(err)
	}

	var buf bytes.Buffer

	if err := WriteMessage(&buf, original); err != nil {
		t.Fatal(err)
	}

	decoded, err := ReadMessage(&buf)
	if err != nil {
		t.Fatal(err)
	}

	if decoded.Header != original.Header {
		t.Fatal("header mismatch")
	}

	if !bytes.Equal(decoded.Payload, original.Payload) {
		t.Fatal("payload mismatch")
	}

	if buf.Len() != 0 {
		t.Fatal("unexpected remaining bytes")
	}
}

func TestReadMultipleMessages(t *testing.T) {
	var buf bytes.Buffer

	for id := uint32(1); id <= 100; id++ {
		m, err := NewMessage(
			TypeRequest,
			id,
			[]byte("hello"),
		)
		if err != nil {
			t.Fatal(err)
		}

		if err := WriteMessage(&buf, m); err != nil {
			t.Fatal(err)
		}
	}

	for id := uint32(1); id <= 100; id++ {
		m, err := ReadMessage(&buf)
		if err != nil {
			t.Fatal(err)
		}

		if m.Header.RequestID != id {
			t.Fatalf("got ID %d, want %d", m.Header.RequestID, id)
		}
	}

	_, err := ReadMessage(&buf)

	if !errors.Is(err, io.EOF) {
		t.Fatalf("expected EOF, got %v", err)
	}
}

func TestReadTruncatedHeader(t *testing.T) {
	buf := bytes.NewReader([]byte("GOVM"))

	_, err := ReadMessage(buf)

	if !errors.Is(err, io.ErrUnexpectedEOF) {
		t.Fatalf("unexpected error: %v", err)
	}
}

func TestReadTruncatedPayload(t *testing.T) {
	var buf bytes.Buffer

	h := NewHeader(TypeRequest, 1, 100)

	if err := WriteHeader(&buf, h); err != nil {
		t.Fatal(err)
	}

	buf.WriteString("hello")

	_, err := ReadMessage(&buf)

	if !errors.Is(err, io.ErrUnexpectedEOF) {
		t.Fatalf("unexpected error: %v", err)
	}
}

func TestReadMissingPayload(t *testing.T) {
	var buf bytes.Buffer

	h := NewHeader(TypeRequest, 1, 100)

	if err := WriteHeader(&buf, h); err != nil {
		t.Fatal(err)
	}

	_, err := ReadMessage(&buf)

	if !errors.Is(err, io.ErrUnexpectedEOF) {
		t.Fatalf("unexpected error: %v", err)
	}
}
