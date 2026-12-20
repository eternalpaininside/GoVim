package realistic

import (
	"sync"
	"time"

	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
)

type requestResult struct {
	status  rpc.StatusCode
	payload []byte
	latency time.Duration
	err     error
}

type pendingRequest struct {
	startedAt time.Time
	done      chan requestResult
}

type pendingRegistry struct {
	mtx      sync.Mutex
	requests map[uint32]*pendingRequest
}

func newPendingRegistry(capacity int) *pendingRegistry {
	return &pendingRegistry{
		requests: make(map[uint32]*pendingRequest, capacity),
	}
}

func (r *pendingRegistry) register(
	id uint32,
	request *pendingRequest,
) bool {
	r.mtx.Lock()
	defer r.mtx.Unlock()

	if _, exists := r.requests[id]; exists {
		return false
	}

	r.requests[id] = request

	return true
}

func (r *pendingRegistry) take(id uint32) (*pendingRequest, bool) {
	r.mtx.Lock()
	defer r.mtx.Unlock()

	request, exists := r.requests[id]
	if exists {
		delete(r.requests, id)
	}

	return request, exists
}

func (r *pendingRegistry) failAll(err error) {
	r.mtx.Lock()
	defer r.mtx.Unlock()

	for id, request := range r.requests {
		request.done <- requestResult{err: err}
		delete(r.requests, id)
	}
}

func (r *pendingRegistry) count() int {
	r.mtx.Lock()
	defer r.mtx.Unlock()

	return len(r.requests)
}
