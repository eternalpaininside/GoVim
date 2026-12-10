package core_transport_rpc

type MethodID uint32

const InvalidMethodID MethodID = 0

func (m MethodID) Valid() bool {
	return m != InvalidMethodID
}

func NewMethodID(
	serviceID, operationID uint16,
) MethodID {
	return MethodID(serviceID)<<16 |
		MethodID(operationID)
}

func (m MethodID) ServiceID() uint16 {
	return uint16(m >> 16)
}

func (m MethodID) OperationID() uint16 {
	return uint16(m)
}
