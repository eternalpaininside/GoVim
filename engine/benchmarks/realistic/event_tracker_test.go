package realistic

import "testing"

func TestEventDeliveryTracker(t *testing.T) {
	tracker := NewEventDeliveryTracker()

	tracker.RecordAttempt(1)
	tracker.RecordAttempt(2)
	tracker.RecordAttempt(3)

	tracker.RecordSent(1)
	tracker.RecordSent(2)
	tracker.RecordSent(3)

	tracker.RecordReceived(1)
	tracker.RecordReceived(2)
	tracker.RecordReceived(2)
	tracker.RecordReceived(99)

	got := tracker.Snapshot()

	want := EventDeliverySnapshot{
		Attempted:  3,
		Sent:       3,
		Received:   2,
		Missing:    1,
		Duplicates: 1,
		Unknown:    1,
	}

	if got != want {
		t.Fatalf("got %+v, want %+v", got, want)
	}
}

func TestEventDeliveryTracker_ReceiveBeforeSent(t *testing.T) {
	tracker := NewEventDeliveryTracker()

	tracker.RecordAttempt(1)
	tracker.RecordReceived(1)
	tracker.RecordSent(1)

	got := tracker.Snapshot()

	want := EventDeliverySnapshot{
		Attempted: 1,
		Sent:      1,
		Received:  1,
	}

	if got != want {
		t.Fatalf("got %+v, want %+v", got, want)
	}
}

func TestEventDeliveryTracker_MultipleReceivers(t *testing.T) {
	tracker := NewEventDeliveryTracker()

	tracker.RecordAttempt(1)
	tracker.RecordAttempt(2)

	tracker.RecordSent(1)
	tracker.RecordSent(2)

	tracker.RecordDelivery(1, 10)
	tracker.RecordDelivery(1, 20)
	tracker.RecordDelivery(1, 30)

	// Повторная доставка тому же клиенту.
	tracker.RecordDelivery(1, 20)

	// Неизвестное событие.
	tracker.RecordDelivery(99, 10)

	got := tracker.Snapshot()

	want := EventDeliverySnapshot{
		Attempted:  2,
		Sent:       2,
		Received:   3,
		Missing:    1,
		Duplicates: 1,
		Unknown:    1,
	}

	if got != want {
		t.Fatalf("got %+v, want %+v", got, want)
	}
}
