package realistic

import "sync"

type EventDeliveryTracker struct {
	mtx       sync.Mutex
	attempted map[uint64]struct{}
	sent      map[uint64]struct{}
	received  map[EventDeliveryKey]struct{}

	duplicates uint64
	unknown    uint64
}
type EventDeliveryKey struct {
	SequenceID uint64
	ReceiverID uint64
}

type EventDeliverySnapshot struct {
	Attempted  uint64
	Sent       uint64
	Received   uint64
	Missing    uint64
	Duplicates uint64
	Unknown    uint64
}

func NewEventDeliveryTracker() *EventDeliveryTracker {
	return &EventDeliveryTracker{
		attempted: make(map[uint64]struct{}),
		sent:      make(map[uint64]struct{}),
		received:  make(map[EventDeliveryKey]struct{}),
	}
}

func (t *EventDeliveryTracker) RecordAttempt(id uint64) {
	t.mtx.Lock()
	defer t.mtx.Unlock()

	t.attempted[id] = struct{}{}
}

func (t *EventDeliveryTracker) RecordSent(id uint64) {
	t.mtx.Lock()
	defer t.mtx.Unlock()

	t.sent[id] = struct{}{}
}

func (t *EventDeliveryTracker) RecordReceived(id uint64) {
	t.RecordDelivery(id, 0)
}

func (t *EventDeliveryTracker) RecordDelivery(
	sequenceID uint64,
	receiverID uint64,
) {
	t.mtx.Lock()
	defer t.mtx.Unlock()

	if _, exists := t.attempted[sequenceID]; !exists {
		t.unknown++
		return
	}

	key := EventDeliveryKey{
		SequenceID: sequenceID,
		ReceiverID: receiverID,
	}

	if _, exists := t.received[key]; exists {
		t.duplicates++
		return
	}

	t.received[key] = struct{}{}
}

func (t *EventDeliveryTracker) Snapshot() EventDeliverySnapshot {
	t.mtx.Lock()
	defer t.mtx.Unlock()

	delivered := make(map[uint64]struct{}, len(t.received))

	for key := range t.received {
		delivered[key.SequenceID] = struct{}{}
	}

	var missing uint64

	for id := range t.sent {
		if _, exists := delivered[id]; !exists {
			missing++
		}
	}

	return EventDeliverySnapshot{
		Attempted:  uint64(len(t.attempted)),
		Sent:       uint64(len(t.sent)),
		Received:   uint64(len(t.received)),
		Missing:    missing,
		Duplicates: t.duplicates,
		Unknown:    t.unknown,
	}
}
