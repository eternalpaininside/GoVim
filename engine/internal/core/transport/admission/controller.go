package core_transport_admission

import "sync/atomic"

type Controller struct {
	limit  int64
	active atomic.Int64
}

// NewController creates a new Conrtoller.
func NewController(
	limit int64,
) *Controller {
	if limit <= 0 {
		panic("admission: limit must be positive")
	}

	return &Controller{
		limit: limit,
	}
}

func (c *Controller) Release() {
	for {
		old := c.active.Load()
		next := old - 1

		if next < 0 {
			panic("admission: release without acquire")
		}

		if c.active.CompareAndSwap(
			old,
			next,
		) {
			return
		}
	}
}

func (c *Controller) TryAcquire() bool {
	for {
		old := c.active.Load()
		if old >= c.limit {
			return false
		}

		next := old + 1
		if c.active.CompareAndSwap(
			old,
			next,
		) {
			return true
		}
	}
}

func (c *Controller) Active() int64 {
	return c.active.Load()
}

func (c *Controller) Limit() int64 {
	return c.limit
}

func (c *Controller) Available() int64 {
	return c.limit - c.active.Load()
}
