package core_transport_unix

import (
	"fmt"
	"net"
	"sync"
	"sync/atomic"
	"time"

	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
)

type Connection struct {
	id   uint64
	conn net.Conn

	readMtx  sync.Mutex
	writeMtx sync.Mutex

	closed atomic.Bool

	readTimeout  time.Duration
	writeTimeout time.Duration
}

// NewConnection creates a new Connection.
func NewConnection(
	id uint64,
	conn net.Conn,
	cfg Config,
) *Connection {
	return &Connection{
		id:           id,
		conn:         conn,
		readTimeout:  cfg.ReadTimeout,
		writeTimeout: cfg.WriteTimeout,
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
			return nil, fmt.Errorf(
				"conn set read deadline: %w",
				err,
			)
		}
	}

	message, err := protocol.ReadMessage(
		c.conn,
	)
	if err != nil {
		c.Close()
		return nil, fmt.Errorf(
			"read message: %w",
			err,
		)
	}

	return message, nil
}

func (c *Connection) Write(
	message *protocol.Message,
) error {
	c.writeMtx.Lock()
	defer c.writeMtx.Unlock()

	if c.IsClosed() {
		return ErrConnectionClosed
	}

	if c.writeTimeout > 0 {
		if err := c.conn.SetWriteDeadline(
			time.Now().Add(c.writeTimeout),
		); err != nil {
			return fmt.Errorf(
				"conn set write deadline: %w",
				err,
			)
		}
	}

	if err := protocol.WriteMessage(
		c.conn,
		message,
	); err != nil {
		c.Close()
		return fmt.Errorf(
			"write message: %w",
			err,
		)
	}

	return nil
}
