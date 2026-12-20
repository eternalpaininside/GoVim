package core_transport_unix

import (
	"errors"
	"fmt"
	"io"
	"net"
	"sync"
	"sync/atomic"
	"time"

	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
)

type Connection struct {
	id   uint64
	conn net.Conn

	reader *protocol.ProtocolReader
	writer *protocol.ProtocolWriter

	readMtx sync.Mutex

	closed atomic.Bool

	readTimeout  time.Duration
	writeTimeout time.Duration

	outbound  *outboundQueue
	writeDone chan struct{}

	metrics *Metrics
}

// NewConnection creates a new Connection.
func NewConnection(
	id uint64,
	conn net.Conn,
	cfg Config,
	metrics *Metrics,
) *Connection {
	if metrics == nil {
		metrics = &Metrics{}
	}

	return &Connection{
		id:           id,
		conn:         conn,
		reader:       protocol.NewReader(conn),
		writer:       protocol.NewWriter(conn),
		readTimeout:  cfg.ReadTimeout,
		writeTimeout: cfg.WriteTimeout,
		outbound: newOutboundQueue(
			cfg.OutBoundQueueCapacity,
		),
		writeDone: make(chan struct{}),
		metrics:   metrics,
	}
}

func (c *Connection) ID() uint64 {
	return c.id
}

func (c *Connection) IsClosed() bool {
	return c.closed.Load()
}

func (c *Connection) Close() error {
	if !c.closed.CompareAndSwap(
		false,
		true,
	) {
		return nil
	}

	c.outbound.close()

	return c.conn.Close()
}

func (c *Connection) Read() (*protocol.Message, error) {
	c.readMtx.Lock()
	defer c.readMtx.Unlock()

	if c.IsClosed() {
		return nil, ErrConnectionClosed
	}

	if c.readTimeout > 0 {
		if err := c.conn.SetReadDeadline(
			time.Now().Add(c.readTimeout),
		); err != nil {
			if !errors.Is(err, net.ErrClosed) {
				c.metrics.OnReadError()
			}

			return nil, fmt.Errorf(
				"conn set read deadline: %w",
				err,
			)
		}
	}

	message, err := c.reader.ReadMessage()
	if err != nil {
		if !errors.Is(err, io.EOF) &&
			!errors.Is(err, net.ErrClosed) {
			c.metrics.OnReadError()
		}

		return nil, errors.Join(
			fmt.Errorf(
				"read message: %w",
				err,
			),
			c.Close(),
		)
	}

	c.metrics.OnMessageReceived(
		message.Size(),
	)

	return message, nil
}

func (c *Connection) ReadInto(
	dest *protocol.Message,
) error {
	c.readMtx.Lock()
	defer c.readMtx.Unlock()

	if c.IsClosed() {
		return ErrConnectionClosed
	}

	if dest == nil {
		return protocol.ErrNilMessage
	}

	if c.readTimeout > 0 {
		if err := c.conn.SetReadDeadline(
			time.Now().Add(c.readTimeout),
		); err != nil {
			if !errors.Is(err, net.ErrClosed) {
				c.metrics.OnReadError()
			}

			return fmt.Errorf(
				"conn set read deadline: %w",
				err,
			)
		}
	}

	if err := c.reader.ReadMessageInto(
		dest,
	); err != nil {
		c.metrics.OnReadError()
		return fmt.Errorf(
			"read message into: %w",
			err,
		)
	}

	c.metrics.messagesReceived.Inc()
	c.metrics.bytesReceived.Add(dest.Size())

	return nil
}

func (c *Connection) write(
	message *protocol.Message,
) error {
	if c.IsClosed() {
		return ErrConnectionClosed
	}

	if message == nil {
		return protocol.ErrNilMessage
	}

	if err := message.Validate(); err != nil {
		return fmt.Errorf(
			"message validate: %w",
			err,
		)
	}

	if c.writeTimeout > 0 {
		if err := c.conn.SetWriteDeadline(
			time.Now().Add(c.writeTimeout),
		); err != nil {
			if !errors.Is(err, net.ErrClosed) {
				c.metrics.OnWriteError()
			}

			return fmt.Errorf(
				"conn set write deadline: %w",
				err,
			)
		}
	}

	if err := c.writer.WriteMessage(
		message,
	); err != nil {
		if !errors.Is(err, net.ErrClosed) {
			c.metrics.OnWriteError()
		}

		return errors.Join(
			fmt.Errorf(
				"write message: %w",
				err,
			),
			c.Close(),
		)
	}

	c.metrics.OnMessageSent(
		message.Size(),
	)

	return nil
}

func (c *Connection) writeLoop() error {
	defer close(c.writeDone)

	for message := range c.outbound.messages {
		err := c.write(message.message)

		c.outbound.complete(message, err)

		if err != nil {
			return fmt.Errorf(
				"connection write message: %w",
				err,
			)
		}
	}

	return nil
}

func (c *Connection) waitWriter() {
	<-c.writeDone

	c.outbound.drain()
}

func (c *Connection) enqueue(
	message outboundMessage,
) error {
	if c.IsClosed() {
		return ErrConnectionClosed
	}

	if !c.outbound.tryEnqueue(message) {
		if c.IsClosed() {
			return ErrConnectionClosed
		}

		return ErrOutboundQueueFull
	}

	return nil
}

func (c *Connection) reserveOutbound() error {
	if c.IsClosed() {
		return ErrConnectionClosed
	}

	if !c.outbound.tryReserve() {
		if c.IsClosed() {
			return ErrConnectionClosed
		}

		return ErrOutboundQueueFull
	}

	return nil
}

func (c *Connection) releaseOutbound() {
	c.outbound.release()
}

func (c *Connection) enqueueReserved(
	message outboundMessage,
) error {
	if !c.outbound.enqueueReserved(message) {
		if c.IsClosed() {
			return ErrConnectionClosed
		}

		return ErrOutboundQueueFull
	}

	return nil
}
