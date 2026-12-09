package core_transport_unix

import (
	"strings"
	"time"
)

type Config struct {
	SocketPath string `envconfig:"SOCKET_PATH" required:"true"`

	MaxConnections        int `envconfig:"MAX_CONNECTIONS" default:"32"`
	MaxConcurrentRequests int `envconfig:"MAX_CONCURRENT_REQUESTS" default:"8"`

	ReadTimeout     time.Duration `envconfig:"READ_TIMEOUT" default:"0s"`
	WriteTimeout    time.Duration `envconfig:"WRITE_TIMEOUT" default:"10s"`
	ShutdownTimeout time.Duration `envconfig:"SHUTDOWN_TIMEOUT" required:"true"`
}

func (c Config) Validate() error {
	if strings.TrimSpace(c.SocketPath) == "" {
		return ErrEmptySocketPath
	}

	if c.MaxConnections <= 0 {
		return ErrInvalidConnectionsCount
	}
	if c.MaxConcurrentRequests <= 0 {
		return ErrInvalidConcurrentRequests
	}

	if c.ReadTimeout < 0 ||
		c.WriteTimeout < 0 ||
		c.ShutdownTimeout < 0 {
		return ErrInvalidTimeout
	}
	return nil
}
