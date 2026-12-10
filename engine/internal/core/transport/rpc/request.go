package core_transport_rpc

import "encoding/binary"

type Request struct {
	Method  MethodID
	Payload []byte
}

func (r Request) Size() int {
	return MethodIDSize +
		len(r.Payload)
}

func DecodeRequest(
	data []byte,
) (Request, error) {
	if len(data) < MethodIDSize {
		return Request{}, ErrInvalidRequest
	}

	method := MethodID(binary.BigEndian.Uint32(
		data,
	))
	if !method.Valid() {
		return Request{}, ErrInvalidMethod
	}

	return Request{
		Method:  method,
		Payload: data[MethodIDSize:],
	}, nil
}

func EncodeRequestInto(
	dst []byte,
	req Request,
) (int, error) {
	if !req.Method.Valid() {
		return 0, ErrInvalidMethod
	}

	if len(dst) < MethodIDSize ||
		len(dst)-MethodIDSize < len(req.Payload) {
		return 0, ErrBufferTooSmall
	}
	
	size := req.Size()
	encodeRequest(dst, req)

	return size, nil
}

func EncodeRequest(
	req Request,
) ([]byte, error) {
	if !req.Method.Valid() {
		return nil, ErrInvalidMethod
	}

	dest := make([]byte, req.Size())
	encodeRequest(dest, req)

	return dest, nil
}

func encodeRequest(
	dst []byte,
	req Request,
) {
	copy(dst[MethodIDSize:], req.Payload)

	binary.BigEndian.PutUint32(
		dst,
		uint32(req.Method),
	)
}
