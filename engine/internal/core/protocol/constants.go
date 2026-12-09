package core_protocol

const (
	Magic   = "GOVM"
	Version = uint8(1)

	HeaderSize     = 16
	MaxPayloadSize = 16 * 1024 * 1024
)

type MessageType uint8

const (
	TypeHandshake MessageType = 1 + iota
	TypeHandshakeAck
	TypeRequest
	TypeResponse
	TypeError
	TypeEvent
	TypeProgress
	TypeCancel
	TypePing
	TypePong
)

func (t MessageType) Valid() bool {
	return t >= TypeHandshake &&
		t <= TypePong
}

type Flags uint16

const (
	FlagNone Flags = iota
)
