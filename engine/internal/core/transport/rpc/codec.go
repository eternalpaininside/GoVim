package core_transport_rpc

import "encoding/binary"

const IdentifierSize = 4

type Identifier interface {
	~uint32
	Valid() bool
}

type Envelope[T Identifier] struct {
	ID      T
	Payload []byte
}

type (
	Call  = Envelope[MethodID]
	Event = Envelope[EventID]
)

func (e Envelope[T]) Size() int {
	return IdentifierSize + len(e.Payload)
}

func Decode[T Identifier](
	data []byte,
) (Envelope[T], error) {
	if len(data) < IdentifierSize {
		return Envelope[T]{}, ErrInvalidEnvelope
	}

	id := T(binary.BigEndian.Uint32(data))

	if !id.Valid() {
		return Envelope[T]{}, ErrInvalidIdentifier
	}

	return Envelope[T]{
		ID:      id,
		Payload: data[IdentifierSize:],
	}, nil
}

func Encode[T Identifier](
	envelope Envelope[T],
) ([]byte, error) {
	if !envelope.ID.Valid() {
		return nil, ErrInvalidIdentifier
	}

	dest := make([]byte, envelope.Size())
	encode(dest, envelope)

	return dest, nil
}

func EncodeInto[T Identifier](
	dest []byte,
	envelope Envelope[T],
) error {
	if !envelope.ID.Valid() {
		return ErrInvalidIdentifier
	}

	if len(dest) < IdentifierSize ||
		len(dest)-IdentifierSize < len(envelope.Payload) {
		return ErrBufferTooSmall
	}

	encode(dest, envelope)

	return nil
}

func encode[T Identifier](
	dest []byte,
	envelope Envelope[T],
) {
	copy(dest[IdentifierSize:], envelope.Payload)

	binary.BigEndian.PutUint32(
		dest,
		uint32(envelope.ID),
	)
}
