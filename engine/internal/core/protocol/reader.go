package core_protocol

import (
	"errors"
	"fmt"
	"io"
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
