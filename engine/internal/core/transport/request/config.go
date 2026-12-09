package core_transport_request

import "time"

type RequestConfig struct {
	MaxConcurrentRequests int64
	DefaultTimeout        time.Duration
}

func (r RequestConfig) Validate() error {
	if r.MaxConcurrentRequests <= 0 {
		return ErrInvalidConcurrentRequests
	}

	if r.DefaultTimeout < 0 {
		return ErrInvalidTimeout
	}

	return nil
}
