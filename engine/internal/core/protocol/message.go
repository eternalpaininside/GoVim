package core_protocol

import "fmt"

type Message struct {
	Header  Header
	Payload []byte
}

// NewMessage creates a new Message.
func NewMessage(
	messageType MessageType,
	requestID uint32,
	payload []byte,
) (*Message, error) {
	if len(payload) > MaxPayloadSize {
		return nil, ErrPayloadTooLarge
	}

	message := &Message{
		Header: NewHeader(
			messageType,
			requestID,
			uint32(len(payload)),
		),
		Payload: payload,
	}

	if err := message.Validate(); err != nil {
		return nil, fmt.Errorf(
			"message validate: %d",
			err,
		)
	}

	return message, nil
}

func (m *Message) Validate() error {
	if err := m.Header.Validate(); err != nil {
		return fmt.Errorf(
			"header validate: %d",
			err,
		)
	}

	if uint64(len(m.Payload)) != uint64(m.Header.Length) {
		return ErrPayloadSizeMismatch
	}

	return nil
}
