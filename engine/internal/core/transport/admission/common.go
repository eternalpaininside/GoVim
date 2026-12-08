package core_transport_admission

type AdmissionController interface {
	// TryAcquire try to take one active
	// connections.
	// 
	// It'll return true if active connections 
	// count less than limit,
	// and false if active connections count more or equal
	// to limit of number connections
	TryAcquire() bool

	// Release set free to one connection
	// and reduce count of active by one
	Release()

	// Active return the number of
	// active connections in controller
	Active() int64

	// Limit return the max number of 
	// active connections which controller may
	// hold
	Limit() int64

	// Avaliable return the number of still free
	// connections. You may to acquire it.
	Available() int64
}
