package realistic

import (
	"math"
	"math/bits"
	"sync/atomic"
	"time"
)

const (
	bucketPrecision = 16
	bucketCount     = 64 * bucketPrecision
)

type LatencyHistogram struct {
	buckets [bucketCount]atomic.Uint64
}

func latencyBucket(value uint64) int {
	if value < bucketPrecision {
		return int(value)
	}

	exponent := bits.Len64(value) - 1
	shift := exponent - 4

	return (shift+1)*bucketPrecision +
		int((value>>shift)-bucketPrecision)
}

func bucketUpperBound(index int) time.Duration {
	if index < bucketPrecision {
		return time.Duration(index)
	}

	shift := index/bucketPrecision - 1
	mantissa := uint64(
		bucketPrecision + index%bucketPrecision,
	)

	return time.Duration(
		((mantissa + 1) << shift) - 1,
	)
}

func (h *LatencyHistogram) Record(value time.Duration) {
	if value < 0 {
		return
	}

	index := latencyBucket(uint64(value))
	h.buckets[index].Add(1)
}

func (h *LatencyHistogram) Percentile(
	percentile float64,
) time.Duration {
	if math.IsNaN(percentile) ||
		percentile < 0 ||
		percentile > 100 {
		return 0
	}

	var snapshot [bucketCount]uint64
	var total uint64

	for i := range h.buckets {
		snapshot[i] = h.buckets[i].Load()
		total += snapshot[i]
	}

	if total == 0 {
		return 0
	}

	target := max(
		uint64(1),
		uint64(math.Ceil(
			float64(total)*percentile/100,
		)),
	)

	var cumulative uint64

	for i, count := range snapshot {
		cumulative += count

		if cumulative >= target {
			return bucketUpperBound(i)
		}
	}

	return 0
}
