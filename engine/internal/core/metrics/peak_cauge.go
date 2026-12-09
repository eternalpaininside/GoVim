package core_metrics

import "sync/atomic"

type PeakGauge struct {
	value atomic.Uint64
}

func (p *PeakGauge) Observe(value uint64) {
	for {
		old := p.value.Load()
		if value <= old {
			return
		}

		if p.value.CompareAndSwap(
			old, value,
		) {
			return
		}
	}
}

func (p *PeakGauge) Value() uint64 {
	return p.value.Load()
}
