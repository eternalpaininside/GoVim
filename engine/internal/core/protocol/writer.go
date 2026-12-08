package core_protocol

import (
	"fmt"
	"io"
	"net"
)

type ProtocolWriter struct {
	writer io.Writer
	conn   *net.UnixConn

	header  [HeaderSize]byte
	vectors [2][]byte
	buffers net.Buffers
}

func NewWriter(
	w io.Writer,
) *ProtocolWriter {
	conn, _ := w.(*net.UnixConn)

	return &ProtocolWriter{
		writer: w,
		conn:   conn,
	}
}

func (pw *ProtocolWriter) WriteHeader(
	h Header,
) error {
	if err := EncodeHeader(
		pw.header[:],
		h,
	); err != nil {
		return fmt.Errorf(
			"protocol encode header: %w",
			err,
		)
	}

	return writeFull(
		pw.writer,
		pw.header[:],
	)
}

func (pw *ProtocolWriter) WriteMessage(m *Message) error {
	if m == nil {
		return ErrNilMessage
	}

	if err := m.Validate(); err != nil {
		return fmt.Errorf(
			"protocol message validate: %w",
			err,
		)
	}

	if pw.conn != nil {
		if err := EncodeHeader(
			pw.header[:],
			m.Header,
		); err != nil {
			return fmt.Errorf(
				"protocol encode header: %w",
				err,
			)
		}

		pw.vectors[0] = pw.header[:]
		pw.vectors[1] = m.Payload
		pw.buffers = pw.vectors[:]

		defer func() {
			clear(pw.vectors[:])
			pw.buffers = nil
		}()

		if n, err := pw.buffers.WriteTo(
			pw.conn,
		); err != nil {
			return fmt.Errorf(
				"protocol buffers write: %w",
				err,
			)
		} else if n != int64(HeaderSize+len(m.Payload)) {
			return io.ErrShortWrite
		}
		return nil
	}

	if err := pw.WriteHeader(
		m.Header,
	); err != nil {
		return fmt.Errorf(
			"protocol write header: %w",
			err,
		)
	}
	return writeFull(
		pw.writer,
		m.Payload,
	)
}
