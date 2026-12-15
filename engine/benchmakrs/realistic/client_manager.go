package realistic

import (
	"context"
	"errors"
	"fmt"
)

type EventHandlerFactory func(clientID uint64) EventHandler

type ClientWorkload func(
	ctx context.Context,
	id uint64,
	client *Client,
)

type managedClient struct {
	id     uint64
	client *Client
	cancel context.CancelFunc
	done   chan struct{}
}

type ClientManager struct {
	ctx                 context.Context
	socketPath          string
	workload            ClientWorkload
	eventHandlerFactory EventHandlerFactory

	clients []*managedClient
	nextID  uint64
	closed  bool
}

func NewClientManager(
	ctx context.Context,
	socketPath string,
	capacity int,
	workload ClientWorkload,
) *ClientManager {
	return &ClientManager{
		ctx:        ctx,
		socketPath: socketPath,
		workload:   workload,
		clients:    make([]*managedClient, 0, capacity),
	}
}

func (m *ClientManager) SetEventHandlerFactory(
	factory EventHandlerFactory,
) error {
	if m.closed {
		return ErrClientClosed
	}

	if m.Count() != 0 {
		return errors.New(
			"cannot change event handler factory with active clients",
		)
	}

	m.eventHandlerFactory = factory

	return nil
}

func (m *ClientManager) Count() int {
	return len(m.clients)
}

func (m *ClientManager) add() error {
	var handler EventHandler

	if m.eventHandlerFactory != nil {
		handler = m.eventHandlerFactory(m.nextID + 1)
	}

	client, err := dialClient(
		m.ctx,
		m.socketPath,
		handler,
	)
	if err != nil {
		return err
	}

	ctx, cancel := context.WithCancel(m.ctx)

	m.nextID++

	managed := &managedClient{
		id:     m.nextID,
		client: client,
		cancel: cancel,
		done:   make(chan struct{}),
	}

	m.clients = append(m.clients, managed)

	go func() {
		defer close(managed.done)

		m.workload(
			ctx,
			managed.id,
			managed.client,
		)
	}()

	return nil
}

func (m *ClientManager) shrink(target int) error {
	removed := m.clients[target:]

	for _, client := range removed {
		client.cancel()
	}

	var result error

	for _, client := range removed {
		result = errors.Join(
			result,
			client.client.Close(),
		)
	}

	for _, client := range removed {
		<-client.done
	}

	clear(removed)

	m.clients = m.clients[:target]

	return result
}

func (m *ClientManager) Resize(target int) error {
	if m.closed {
		return ErrClientClosed
	}

	if target < 0 {
		return fmt.Errorf(
			"invalid client count: %d",
			target,
		)
	}

	current := len(m.clients)

	switch {
	case target > current:
		for len(m.clients) < target {
			if err := m.add(); err != nil {
				return errors.Join(
					err,
					m.shrink(current),
				)
			}
		}

	case target < current:
		return m.shrink(target)
	}

	return nil
}

func (m *ClientManager) Close() error {
	if m.closed {
		return nil
	}

	m.closed = true

	return m.shrink(0)
}
