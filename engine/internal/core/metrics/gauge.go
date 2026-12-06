package core_metrics

import "sync/atomic"

type Gauge struct {
	value atomic.Int64
}

func (g *Gauge) Inc() int64 {
	return g.value.Add(1)
}

func (g *Gauge) Dec() int64 {
	return g.value.Add(-1)
}

func (g *Gauge) Add(delta int64) int64 {
	return g.value.Add(delta)
}

func (g *Gauge) Sub(delta int64) int64 {
	return g.value.Add(-delta)
}

func (g *Gauge) Set(value int64) {
	g.value.Store(value)
}

func (g *Gauge) Value() int64 {
	return g.value.Load()
}
