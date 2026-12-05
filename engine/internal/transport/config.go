package transport

import (
	"strings"
	"time"
)

const (
	DefaultMaxConns = 32
	DefaultReadTimeout = 0 * time.Second
	DefaultWritetimeout = 10 * time.Second
)

type Config struct {
	SocketPath string `envconfig:"SOCKET_PATH" required:"true"`

	MaxConnections int `envconfig:"MAX_CONNECTIONS" default:"32"`

	ReadTimeout time.Duration `envconfig:"READ_TIMEOUT" default:"0s"`
	WriteTimeout time.Duration `envconfig:"WRITE_TIMEOUT" default:"10s"`
}

func (c Config) Validate() error {
	if strings.TrimSpace(c.SocketPath) == "" {
		return ErrEmptySocketPath 
	}

	if c.MaxConnections <= 0 {
		return ErrInvalidConnectionsCount 
	}

	if c.ReadTimeout < 0 ||
	c.WriteTimeout < 0 {
		return ErrInvalidTimeout
	}
	return nil
}
