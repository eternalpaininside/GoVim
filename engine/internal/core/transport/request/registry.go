package core_transport_request

import "sync"

type requests map[uint64]*Request

type connections map[uint64]requests

type Registry struct {
	mtx sync.RWMutex

	conns         connections
	pool          sync.Pool
	requestsCount int
}

func NewRegistry() *Registry {
	return &Registry{
		conns: make(connections),
		pool: sync.Pool{
			New: func() any {
				return make(requests)
			},
		},
	}
}

func (r *Registry) Register(
	req *Request,
) bool {
	id := req.ID()

	r.mtx.Lock()
	defer r.mtx.Unlock()

	reqs, ok := r.conns[id.ConnectionID]
	if !ok {
		reqs = r.pool.Get().(requests)
		r.conns[id.ConnectionID] = reqs
	}

	if _, ok = reqs[id.RequestID]; ok {
		return false
	}

	reqs[id.RequestID] = req
	r.requestsCount++

	return true
}

func (r *Registry) Get(
	id ID,
) (*Request, bool) {
	r.mtx.RLock()
	defer r.mtx.RUnlock()

	reqs := r.conns[id.ConnectionID]
	req, exists := reqs[id.RequestID]

	return req, exists
}

func (r *Registry) Remove(
	req *Request,
) bool {
	id := req.ID()

	r.mtx.Lock()
	defer r.mtx.Unlock()

	reqs := r.conns[id.ConnectionID]
	cur, ok := reqs[id.RequestID]
	if !ok ||
		cur != req {
		return false
	}

	delete(reqs, id.RequestID)
	if len(reqs) == 0 {
		delete(r.conns, id.ConnectionID)
		r.pool.Put(reqs)
	}
	r.requestsCount--

	return true
}

func (r *Registry) ConnectionRequests(
	connectionID uint64,
) []*Request {
	r.mtx.RLock()
	defer r.mtx.RUnlock()

	reqs := r.conns[connectionID]
	if len(reqs) == 0 {
		return nil
	}

	result := make([]*Request, 0, len(reqs))
	for _, req := range reqs {
		result = append(result, req)
	}

	return result
}

func (r *Registry) Count() int {
	r.mtx.RLock()
	defer r.mtx.RUnlock()

	return r.requestsCount
}

func (r *Registry) ConnectionCount(
	connectionID uint64,
) int {
	r.mtx.RLock()
	defer r.mtx.RUnlock()

	return len(
		r.conns[connectionID],
	)
}

func (r *Registry) Cancel(id ID) bool {
	req, ok := r.Get(id)
	if !ok ||
		req.IsTerminal() {
		return false
	}

	req.Cancel()
	return true
}

func (r *Registry) CancelConnection(
	connectionID uint64,
) {
	reqs := r.ConnectionRequests(
		connectionID,
	)

	for _, req := range reqs {
		if !req.IsTerminal() {
			req.Cancel()
		}
	}
}
