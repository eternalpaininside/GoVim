package core_protocol

import (
	"bufio"
	"errors"
	"fmt"
	"io"
)

const readerBufferSize = 4 * 1024

type ProtocolReader struct {
	reader io.Reader
	header [HeaderSize]byte
}

func NewReader(r io.Reader) *ProtocolReader {
	return &ProtocolReader{
		reader: bufio.NewReaderSize(
			r,
			readerBufferSize,
		),
	}
}

func (pr *ProtocolReader) ReadHeader() (Header, error) {
	if _, err := io.ReadFull(
		pr.reader,
		pr.header[:],
	); err != nil {
		return Header{}, fmt.Errorf(
			"read full protocol reader: %w",
			err,
		)
	}

	return DecodeHeader(pr.header[:])
}

func (pr *ProtocolReader) ReadMessage() (*Message, error) {
	header, err := pr.ReadHeader()
	if err != nil {
		return nil, fmt.Errorf(
			"protocol read header: %w",
			err,
		)
	}

	var payload []byte
	if header.Length > 0 {
		payload = make([]byte, header.Length)
		if _, err := io.ReadFull(
			pr.reader,
			payload,
		); err != nil {
			if errors.Is(err, io.EOF) {
				err = io.ErrUnexpectedEOF
			}

			return nil, fmt.Errorf(
				"read full payload: %w",
				err,
			)
		}
	}

	return &Message{
		Header:  header,
		Payload: payload,
	}, nil
}

// ReadMessageInto reads message into dest,
// reusing its payload buffer when possible.
//
// Previously returned payload data may be
// overwritten, including on read failuer.
//
// The caller must not access dest concurently
// with this method.
func (pr *ProtocolReader) ReadMessageInto(
	dest *Message,
) error {
	if dest == nil {
		return ErrNilMessage
	}

	header, err := pr.ReadHeader()
	if err != nil {
		return fmt.Errorf(
			"read protocol header: %w",
			err,
		)
	}

	size := int(header.Length)
	payload := dest.Payload

	if cap(payload) < size {
		payload = make([]byte, size)
	} else {
		payload = payload[:size]
	}

	if header.Length > 0 {
		if _, err := io.ReadFull(
			pr.reader,
			payload,
		); err != nil {
			if errors.Is(err, io.EOF) {
				err = io.ErrUnexpectedEOF
			}
			return fmt.Errorf(
				"protocol read full payload: %w",
				err,
			)
		}
	}

	dest.Header = header
	dest.Payload = payload

	return nil
}
