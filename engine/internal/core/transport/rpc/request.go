package core_transport_rpc

import "encoding/binary"

type Call struct {
	Method  MethodID
	Payload []byte
}

func (c Call) Size() int {
	return MethodIDSize +
		len(c.Payload)
}

func DecodeCall(
	data []byte,
) (Call, error) {
	if len(data) < MethodIDSize {
		return Call{}, ErrInvalidCall
	}

	method := MethodID(binary.BigEndian.Uint32(
		data,
	))
	if !method.Valid() {
		return Call{}, ErrInvalidMethod
	}

	return Call{
		Method:  method,
		Payload: data[MethodIDSize:],
	}, nil
}

func EncodeCallInto(
	dst []byte,
	call Call,
) (int, error) {
	if !call.Method.Valid() {
		return 0, ErrInvalidMethod
	}

	if len(dst) < MethodIDSize ||
		len(dst)-MethodIDSize < len(call.Payload) {
		return 0, ErrBufferTooSmall
	}

	size := call.Size()
	encodeCall(dst, call)

	return size, nil
}

func EncodeCall(
	call Call,
) ([]byte, error) {
	if !call.Method.Valid() {
		return nil, ErrInvalidMethod
	}

	dest := make([]byte, call.Size())
	encodeCall(dest, call)

	return dest, nil
}

func encodeCall(
	dst []byte,
	call Call,
) {
	copy(dst[MethodIDSize:], call.Payload)

	binary.BigEndian.PutUint32(
		dst,
		uint32(call.Method),
	)
}
