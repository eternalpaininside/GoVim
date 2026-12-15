package core_transport_rpc

type EventID uint32

func NewEventID(
	serviceID, eventID uint16,
) EventID {
	return EventID(serviceID)<<16 |
		EventID(eventID)
}

func (e EventID) Valid() bool {
	return e != 0
}

func (id EventID) ServiceID() uint16 {
	return uint16(id >> 16)
}

func (id EventID) EventID() uint16 {
	return uint16(id)
}
