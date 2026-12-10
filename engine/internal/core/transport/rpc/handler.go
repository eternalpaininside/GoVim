package core_transport_rpc

import "context"

type Handler func(
	ctx context.Context,
	payload []byte,
) ([]byte, error)
