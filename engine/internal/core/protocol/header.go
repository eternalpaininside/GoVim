package core_protocol

type Header struct {
	Magic     [4]byte
	Version   uint8
	Type      MessageType
	Flags     Flags
	RequestID uint32
	Length    uint32
}

// NewHeader creates a new Header.
func NewHeader(
	messageType MessageType,
	requestID uint32,
	length uint32,
) Header {
	return Header{
		Magic:     [4]byte{'G', 'O', 'V', 'M'},
		Version:   Version,
		Type:      messageType,
		Flags:     FlagNone,
		RequestID: requestID,
		Length:    length,
	}
}

func (h Header) Validate() error {
	if string(h.Magic[:]) != Magic {
		return ErrInvalidMagic
	}

	if h.Version != Version {
		return ErrUnsupportedVersion
	}

	if !h.Type.Valid() {
		return ErrInvalidMessageType
	}
	if h.Type == TypeCancel &&
		h.Length != 0 {
		return ErrUnexpectedPayload
	}

	if h.Flags != FlagNone {
		return ErrUnsupportedFlags
	}

	if h.Length > MaxPayloadSize {
		return ErrPayloadTooLarge
	}

	return nil
}
