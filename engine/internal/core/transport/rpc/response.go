package core_transport_rpc

import (
	"encoding/binary"
)

type Response struct {
	Status  StatusCode
	Payload []byte
}

func (r Response) Size() int {
	return StatusCodeSize +
		len(r.Payload)
}

func (r Response) IsSuccess() bool {
	return r.Status.IsSuccess()
}

func DecodeResponse(
	data []byte,
) (Response, error) {
	if len(data) < StatusCodeSize {
		return Response{}, ErrInvalidResponse
	}

	return Response{
		Status: StatusCode(
			binary.BigEndian.Uint16(data),
		),
		Payload: data[StatusCodeSize:],
	}, nil
}

func EncodeResponseInto(
	dst []byte,
	resp Response,
) (int, error) {
	if len(dst) < StatusCodeSize ||
		len(dst)-StatusCodeSize < len(resp.Payload) {
		return 0, ErrBufferTooSmall
	}

	size := resp.Size()
	encodeResponse(dst, resp)

	return size, nil
}

func EncodeResponse(
	response Response,
) []byte {
	dest := make([]byte, response.Size())
	encodeResponse(dest, response)

	return dest
}

func encodeResponse(
	dest []byte,
	response Response,
) {
	copy(dest[StatusCodeSize:], response.Payload)

	binary.BigEndian.PutUint16(
		dest,
		uint16(response.Status),
	)
}

func ErrorResponse(
	err error,
) Response {
	status := StatusFromError(err)

	var payload []byte

	if status != StatusOK &&
		status != StatusInternalError {
		payload = []byte(err.Error())
	}

	return Response{
		Status:  status,
		Payload: payload,
	}
}
