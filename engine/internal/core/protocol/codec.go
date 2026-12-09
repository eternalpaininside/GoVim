package core_protocol

import (
	"encoding/binary"
	"fmt"
	"io"
	"net"
)

func EncodeHeader(
	dest []byte,
	h Header,
) error {
	if len(dest) < HeaderSize {
		return ErrBufferTooSmall
	}

	if err := h.Validate(); err != nil {
		return fmt.Errorf(
			"header validate: %w",
			err,
		)
	}

	copy(dest[0:4], h.Magic[:])
	dest[4] = h.Version
	dest[5] = byte(h.Type)

	binary.BigEndian.PutUint16(
		dest[6:8],
		uint16(h.Flags),
	)

	binary.BigEndian.PutUint32(
		dest[8:12],
		h.RequestID,
	)
	binary.BigEndian.PutUint32(
		dest[12:16],
		h.Length,
	)
	return nil
}

func DecodeHeader(
	src []byte,
) (Header, error) {
	if len(src) != HeaderSize {
		return Header{}, ErrInvalidHeaderSize
	}

	var h Header

	copy(h.Magic[:], src[0:4])
	h.Version = src[4]
	h.Type = MessageType(src[5])
	h.Flags = Flags(
		binary.BigEndian.Uint16(src[6:8]),
	)
	h.RequestID = binary.BigEndian.Uint32(
		src[8:12],
	)
	h.Length = binary.BigEndian.Uint32(
		src[12:16],
	)

	if err := h.Validate(); err != nil {
		return Header{}, fmt.Errorf(
			"header validate: %w",
			err,
		)
	}

	return h, nil
}

func EncodeMessage(
	dest []byte,
	m *Message,
) (int, error) {
	if m == nil {
		return 0, ErrNilMessage
	}

	if err := m.Validate(); err != nil {
		return 0, fmt.Errorf(
			"message validate: %w",
			err,
		)
	}

	size := HeaderSize + len(m.Payload)
	if len(dest) < size {
		return 0, ErrBufferTooSmall
	}

	if err := EncodeHeader(
		dest[:HeaderSize],
		m.Header,
	); err != nil {
		return 0, fmt.Errorf(
			"encode header: %w",
			err,
		)
	}

	copy(dest[HeaderSize:size], m.Payload)
	return size, nil
}

// DecodeMessage decodes exactly one complete frame
// The returned payload aliases src
// The caller must not modify or reuse src while
// the returned message in use
func DecodeMessage(
	src []byte,
) (*Message, error) {
	if len(src) < HeaderSize {
		return nil, ErrInvalidHeaderSize
	}

	header, err := DecodeHeader(
		src[:HeaderSize],
	)
	if err != nil {
		return nil, fmt.Errorf(
			"decode header: %w",
			err,
		)
	}

	size := HeaderSize + int(header.Length)
	if len(src) != size {
		return nil, ErrPayloadSizeMismatch
	}

	return &Message{
		Header:  header,
		Payload: src[HeaderSize:size:size],
	}, nil
}

func ReadHeader(
	r io.Reader,
) (Header, error) {
	var buf [HeaderSize]byte

	if _, err := io.ReadFull(
		r,
		buf[:],
	); err != nil {
		return Header{}, fmt.Errorf(
			"read full: %w",
			err,
		)
	}

	return DecodeHeader(buf[:])
}

func ReadMessage(
	r io.Reader,
) (*Message, error) {
	header, err := ReadHeader(r)
	if err != nil {
		return nil, fmt.Errorf(
			"read header: %w",
			err,
		)
	}

	var payload []byte
	if header.Length > 0 {
		payload = make([]byte, int(header.Length))

		if _, err := io.ReadFull(
			r,
			payload,
		); err != nil {
			if err == io.EOF {
				err = io.ErrUnexpectedEOF
			}

			return nil, fmt.Errorf(
				"read full: %w",
				err,
			)
		}
	}

	return &Message{
		Header:  header,
		Payload: payload,
	}, nil
}

func writeFull(
	w io.Writer,
	data []byte,
) error {
	for len(data) > 0 {
		n, err := w.Write(data)
		if err != nil {
			return err
		}

		if n <= 0 || n > len(data) {
			return io.ErrShortWrite
		}

		data = data[n:]
	}
	return nil
}

func WriteHeader(
	w io.Writer,
	h Header,
) error {
	var buf [HeaderSize]byte

	if err := EncodeHeader(
		buf[:],
		h,
	); err != nil {
		return fmt.Errorf(
			"encode header: %w",
			err,
		)
	}

	return writeFull(w, buf[:])
}

func WriteMessage(
	w io.Writer,
	m *Message,
) error {
	if m == nil {
		return ErrNilMessage
	}

	if err := m.Validate(); err != nil {
		return fmt.Errorf(
			"messsage validate: %w",
			err,
		)
	}

	switch t := w.(type) {
	case *net.UnixConn:
		var buf [HeaderSize]byte

		if err := EncodeHeader(
			buf[:],
			m.Header,
		); err != nil {
			return fmt.Errorf(
				"encode header: %w",
				err,
			)
		}

		buffers := net.Buffers{
			buf[:],
			m.Payload,
		}

		n, err := buffers.WriteTo(t)
		if err != nil {
			return fmt.Errorf(
				"write to buffers: %w",
				err,
			)
		}

		if n != int64(HeaderSize+len(m.Payload)) {
			return io.ErrShortWrite
		}

		return nil
	default:
		if err := WriteHeader(
			w,
			m.Header,
		); err != nil {
			return fmt.Errorf(
				"write header: %w",
				err,
			)
		}

		return writeFull(w, m.Payload)

	}
}
