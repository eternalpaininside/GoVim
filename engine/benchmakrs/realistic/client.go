package realistic

import (
	"context"
	"errors"
	"fmt"
	"net"
	"sync"
	"time"

	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
)

const (
	DefaultWriteQueueCapacity = 16
	DefaultMaxInFlight        = 8
	DefaultWriteTimeout       = 5 * time.Second
)

var (
	ErrClientClosed       = errors.New("client closed")
	ErrRequestIDExhausted = errors.New("request ID exhausted")
	ErrUnexpectedMessage  = errors.New("unexpected message")
)

var requestMessagePool messagePool

type EventHandler func(event rpc.Event) error

type Client struct {
	conn net.Conn

	reader *protocol.ProtocolReader
	writer *protocol.ProtocolWriter

	eventHandler EventHandler

	pending *pendingRegistry

	outbound chan *protocol.Message
	inflight chan struct{}

	pool *messagePool

	mtx    sync.Mutex
	nextID uint32
	closed bool

	done chan struct{}
	wg   sync.WaitGroup

	closeErr error
}

func DialClient(
	ctx context.Context,
	socketPath string,
) (*Client, error) {
	return dialClient(ctx, socketPath, nil)
}

func dialClient(
	ctx context.Context,
	socketPath string,
	eventHandler EventHandler,
) (*Client, error) {
	var dialer net.Dialer

	conn, err := dialer.DialContext(ctx, "unix", socketPath)
	if err != nil {
		return nil, err
	}

	client := &Client{
		conn:         conn,
		reader:       protocol.NewReader(conn),
		writer:       protocol.NewWriter(conn),
		pending:      newPendingRegistry(DefaultMaxInFlight),
		outbound:     make(chan *protocol.Message, DefaultWriteQueueCapacity),
		inflight:     make(chan struct{}, DefaultMaxInFlight),
		eventHandler: eventHandler,
		pool:         &requestMessagePool,
		done:         make(chan struct{}),
	}

	client.wg.Add(2)

	go client.readLoop()
	go client.writeLoop()

	return client, nil
}

func (c *Client) handleEvent(
	message *protocol.Message,
) error {
	event, err := rpc.Decode[rpc.EventID](
		message.Payload,
	)
	if err != nil {
		return err
	}

	if c.eventHandler == nil {
		return nil
	}

	return c.eventHandler(event)
}

func (c *Client) prepareRequest(
	id uint32,
	method rpc.MethodID,
	payload []byte,
) (*protocol.Message, error) {
	call := rpc.Call{
		ID:      method,
		Payload: payload,
	}

	message := c.pool.acquire(call.Size())

	if err := rpc.EncodeInto(
		message.Payload,
		call,
	); err != nil {
		c.pool.release(message)
		return nil, err
	}

	message.Header = protocol.NewHeader(
		protocol.TypeRequest,
		id,
		uint32(len(message.Payload)),
	)

	if err := message.Validate(); err != nil {
		c.pool.release(message)
		return nil, err
	}

	return message, nil
}

var ErrClientOutboundFull = errors.New(
	"client outbound queue is full",
)

func (c *Client) enqueue(
	message *protocol.Message,
) error {
	c.mtx.Lock()
	defer c.mtx.Unlock()

	if c.closed {
		return ErrClientClosed
	}

	select {
	case c.outbound <- message:
		return nil

	default:
		return ErrClientOutboundFull
	}
}

func (c *Client) Close() error {
	c.shutdown(ErrClientClosed)
	c.wg.Wait()

	return c.closeErr
}

func (c *Client) Done() <-chan struct{} {
	return c.done
}

func (c *Client) shutdown(err error) {
	c.mtx.Lock()
	defer c.mtx.Unlock()

	if c.closed {
		return
	}

	c.closed = true

	close(c.done)
	close(c.outbound)

	c.closeErr = c.conn.Close()

	c.pending.failAll(err)
}

func (c *Client) writeLoop() {
	defer c.wg.Done()

	defer func() {
		for message := range c.outbound {
			c.pool.release(message)
		}
	}()

	for message := range c.outbound {
		if err := c.writeMessage(message); err != nil {
			c.pool.release(message)
			c.shutdown(err)
			return
		}

		c.pool.release(message)
	}
}

func (c *Client) writeMessage(
	message *protocol.Message,
) error {
	if err := c.conn.SetWriteDeadline(
		time.Now().Add(DefaultWriteTimeout),
	); err != nil {
		return err
	}

	return c.writer.WriteMessage(message)
}

func (c *Client) readLoop() {
	defer c.wg.Done()

	var message protocol.Message

	for {
		if err := c.reader.ReadMessageInto(&message); err != nil {
			c.shutdown(err)
			return
		}

		switch message.Header.Type {
		case protocol.TypeResponse:
			if err := c.handleResponse(&message); err != nil {
				c.shutdown(err)
				return
			}

		case protocol.TypeEvent:
			if err := c.handleEvent(&message); err != nil {
				c.shutdown(err)
				return
			}

		default:
			c.shutdown(ErrUnexpectedMessage)
			return
		}
	}
}

func (c *Client) handleResponse(
	message *protocol.Message,
) error {
	response, err := rpc.DecodeResponse(message.Payload)
	if err != nil {
		return err
	}

	request, exists := c.pending.take(
		message.Header.RequestID,
	)

	if !exists {
		return fmt.Errorf(
			"unexpected response ID: %d",
			message.Header.RequestID,
		)
	}

	request.done <- requestResult{
		status:  response.Status,
		payload: append([]byte(nil), response.Payload...),
		latency: time.Since(request.startedAt),
	}

	return nil
}

func (c *Client) registerRequest() (
	uint32,
	*pendingRequest,
	error,
) {
	c.mtx.Lock()
	defer c.mtx.Unlock()

	if c.closed {
		return 0, nil, ErrClientClosed
	}

	if c.nextID == ^uint32(0) {
		return 0, nil, ErrRequestIDExhausted
	}

	c.nextID++

	request := &pendingRequest{
		startedAt: time.Now(),
		done:      make(chan requestResult, 1),
	}

	if !c.pending.register(c.nextID, request) {
		return 0, nil, fmt.Errorf(
			"duplicate request ID: %d",
			c.nextID,
		)
	}

	return c.nextID, request, nil
}

func (c *Client) Call(
	ctx context.Context,
	method rpc.MethodID,
	payload []byte,
) (requestResult, error) {
	select {
	case <-ctx.Done():
		return requestResult{}, ctx.Err()

	case <-c.done:
		return requestResult{}, ErrClientClosed

	case c.inflight <- struct{}{}:
	}

	defer func() {
		<-c.inflight
	}()

	id, pending, err := c.registerRequest()
	if err != nil {
		return requestResult{}, err
	}

	message, err := c.prepareRequest(
		id,
		method,
		payload,
	)
	if err != nil {
		c.pending.take(id)
		return requestResult{}, err
	}

	if err := ctx.Err(); err != nil {
		c.pending.take(id)
		c.pool.release(message)

		return requestResult{}, err
	}

	if err := c.enqueue(message); err != nil {
		c.pending.take(id)
		c.pool.release(message)

		return requestResult{}, err
	}

	// Ownership of message belongs to writeLoop.

	select {
	case result := <-pending.done:
		return result, result.err

	case <-ctx.Done():
		select {
		case result := <-pending.done:
			return result, result.err
		default:
		}

		if err := c.sendCancel(id); err != nil {
			c.shutdown(err)
			return requestResult{}, err
		}

		return requestResult{}, ctx.Err()
	}
}

func (c *Client) sendCancel(requestID uint32) error {
	message := c.pool.acquire(0)

	message.Header = protocol.NewHeader(
		protocol.TypeCancel,
		requestID,
		0,
	)

	if err := c.enqueue(message); err != nil {
		c.pool.release(message)
		return err
	}

	return nil
}
