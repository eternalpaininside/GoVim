package core_transport_request

import "errors"

var (
	ErrDuplicateRequest = errors.New(
		"request already registred",
	)
	ErrOverloaded = errors.New(
		"request limit reached",
	)
	ErrInvalidRequestState = errors.New(
		"invalid request state",
	)
	ErrInvalidConcurrentRequests = errors.New(
		"max concurent requests must be positive",
	)
	ErrInvalidTimeout = errors.New(
		"default timeout must not be negative",
	)
)
