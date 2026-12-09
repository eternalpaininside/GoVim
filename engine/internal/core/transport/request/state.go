package core_transport_request

type State uint32

const (
	StatePending State = iota
	StateQueued
	StateRunning
	StateCompleted
	StateFailed
	StateCancelled
	StateTimedOut
	StateRejected
)

func (s State) IsTerminal() bool {
	switch s {
	case StateCompleted,
		StateFailed,
		StateCancelled,
		StateTimedOut,
		StateRejected:
		return true
	default:
		return false
	}
}

func (s State) String() string {
	switch s {
	case StatePending:
		return "pending"
	case StateQueued:
		return "queued"
	case StateRunning:
		return "running"
	case StateCompleted:
		return "completed"
	case StateFailed:
		return "failed"
	case StateCancelled:
		return "cancelled"
	case StateTimedOut:
		return "timed_out"
	case StateRejected:
		return "rejected"
	default:
		return "unknown"
	}
}

func (s State) CanTransitionTo(next State) bool {
	switch s {
	case StatePending:
		return next == StateQueued ||
			next == StateRunning ||
			next == StateCancelled ||
			next == StateTimedOut ||
			next == StateRejected

	case StateQueued:
		return next == StateRunning ||
			next == StateCancelled ||
			next == StateTimedOut

	case StateRunning:
		return next == StateCompleted ||
			next == StateFailed ||
			next == StateCancelled ||
			next == StateTimedOut

	default:
		return false
	}
}
