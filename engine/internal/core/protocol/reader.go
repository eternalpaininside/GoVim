package core_protocol

import (
	"errors"
	"fmt"
	"io"
	"slices"
)

type ProtocolReader struct {
	reader io.Reader
	header [HeaderSize]byte
}

func NewReader(r io.Reader) *ProtocolReader {
	return &ProtocolReader{
		reader: r,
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

	var payload []byte
	if header.Length > 0 {
		size := int(header.Length)
		
		if cap(payload) < size {
			payload = slices.Grow(payload, size)
		} else {
			payload = payload[:size]
		}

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
