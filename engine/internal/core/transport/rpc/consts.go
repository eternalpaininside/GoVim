package core_transport_rpc

type StatusCode uint16

const (
	StatusCodeSize = 2
	MethodIDSize   = 4
)

const (
	StatusOK StatusCode = iota
	StatusInvalidRequest
	StatusMethodNotFound
	StatusInvalidArguments
	StatusOverloaded
	StatusDuplicateRequest
	StatusCancelled
	StatusTimeout
	StatusInternalError
)

func (s StatusCode) IsSuccess() bool {
	return s == StatusOK
}
