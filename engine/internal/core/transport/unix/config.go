package core_transport_unix

import (
	"strings"
	"time"

	request "github.com/eternalpaininside/GoVim/engine/internal/core/transport/request"
)

type Config struct {
	SocketPath string `envconfig:"SOCKET_PATH" required:"true"`

	MaxConnections        int           `envconfig:"MAX_CONNECTIONS" default:"32"`
	MaxConcurrentRequests int64         `envconfig:"MAX_CONCURRENT_REQUESTS" default:"8"`
	RequestTimeout        time.Duration `envconfig:"REQUEST_TIMEOUT" default:"0s"`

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

	if c.ReadTimeout < 0 ||
		c.WriteTimeout < 0 ||
		c.ShutdownTimeout < 0 {
		return ErrInvalidTimeout
	}
	return c.requestConfig().Validate()
}

func (c Config) requestConfig() request.RequestConfig {
	return request.RequestConfig{
		MaxConcurrentRequests: c.MaxConcurrentRequests,
		DefaultTimeout:        c.RequestTimeout,
	}
}
