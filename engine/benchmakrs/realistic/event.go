package realistic

import (
	"encoding/binary"
	"errors"
	"time"

	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
)

const eventHeaderSize = 16

var ErrInvalidEventPayload = errors.New(
	"invalid event payload",
)

type eventHeader struct {
	SequenceID uint64
	SentAt     time.Time
}

func encodeEventHeader(
	dst []byte,
	sequenceID uint64,
	sentAt time.Time,
) error {
	if len(dst) < eventHeaderSize {
		return ErrInvalidEventPayload
	}

	binary.BigEndian.PutUint64(
		dst[:8],
		sequenceID,
	)

	binary.BigEndian.PutUint64(
		dst[8:16],
		uint64(sentAt.UnixNano()),
	)

	return nil
}

func decodeEventHeader(
	src []byte,
) (eventHeader, error) {
	if len(src) < eventHeaderSize {
		return eventHeader{}, ErrInvalidEventPayload
	}

	return eventHeader{
		SequenceID: binary.BigEndian.Uint64(src[:8]),
		SentAt: time.Unix(
			0,
			int64(binary.BigEndian.Uint64(src[8:16])),
		),
	}, nil
}

var WorkloadEventID = rpc.NewEventID(1, 1)

func NewEventHandler(
	metrics *EventMetrics,
	tracker *EventDeliveryTracker,
	receiverID uint64,
) EventHandler {
	return func(event rpc.Event) error {
		if event.ID != WorkloadEventID {
			return ErrUnexpectedMessage
		}

		header, err := decodeEventHeader(event.Payload)
		if err != nil {
			return err
		}

		metrics.RecordReceive(
			len(event.Payload),
			time.Since(header.SentAt),
		)

		tracker.RecordDelivery(
			header.SequenceID,
			receiverID,
		)

		return nil
	}
}
