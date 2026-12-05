package core_config

import (
	"fmt"

	core_transport_unix "github.com/eternalpaininside/GoVim/engine/internal/core/transport/unix"
	"github.com/kelseyhightower/envconfig"
)

type Config struct {
	Transport core_transport_unix.Config
}

func NewConfig() (*Config, error) {
	var cfg Config
	if err := envconfig.Process(
		"GOVIM", 
		&cfg,
	); err != nil {
		return nil, fmt.Errorf(
			"envconfig process: %w",
			err,
		)
	}

	if err := cfg.Validate(); err != nil {
		return nil, fmt.Errorf(
			"config validate: %w",
			err,
		)
	}
	return &cfg, nil
}

func NewConfigMust() *Config {
	cfg, err := NewConfig()
	if err != nil {
		panic(err)
	}

	return cfg
}

func (c Config) Validate() error {
	if err := c.Transport.Validate(); err != nil {
		return fmt.Errorf(
			"transport config validate: %w",
			err,
		)
	}
	return nil
}
