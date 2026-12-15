package realistic

import (
	"errors"
	"time"
)

const (
	DefaultSeed = 42

	DefaultMinClients = 1
	DefaultMaxClients = 37

	DefaultMinPhaseDuration = 100 * time.Millisecond
	DefaultMaxPhaseDuration = 500 * time.Millisecond

	MinPayloadSize = 16
	MaxPayloadSize = 256 * 1024

	DefaultMinInFlight          = 1
	DefaultMaxInFlightPerClient = 8

	DefaultMinEventInterval = 10 * time.Millisecond
	DefaultMaxEventInterval = 100 * time.Millisecond
)

const (
	DefaultCancellationRate = 0.05
	DefaultDelayedCallRate  = 0.10

	DefaultMinCancelDelay = time.Millisecond
	DefaultMaxCancelDelay = 10 * time.Millisecond
)

const (
	DefaultMinBroadcastInterval = 100 * time.Millisecond
	DefaultMaxBroadcastInterval = 500 * time.Millisecond
)

type WorkloadConfig struct {
	MinBroadcastInterval time.Duration
	MaxBroadcastInterval time.Duration
	Seed                 int64
	CancellationRate     float64
	DelayedCallRate      float64

	MinCancelDelay time.Duration
	MaxCancelDelay time.Duration

	MinClients int
	MaxClients int

	MinPhaseDuration time.Duration
	MaxPhaseDuration time.Duration

	MinInFlight int
	MaxInFlight int

	MinEventInterval time.Duration
	MaxEventInterval time.Duration
}

func DefaultWorkloadConfig() WorkloadConfig {
	return WorkloadConfig{
		CancellationRate: DefaultCancellationRate,
		DelayedCallRate:  DefaultDelayedCallRate,

		MinCancelDelay:       DefaultMinCancelDelay,
		MaxCancelDelay:       DefaultMaxCancelDelay,
		MinBroadcastInterval: DefaultMinBroadcastInterval,
		MaxBroadcastInterval: DefaultMaxBroadcastInterval,
		Seed:                 DefaultSeed,
		MinClients:           DefaultMinClients,
		MaxClients:           DefaultMaxClients,
		MinPhaseDuration:     DefaultMinPhaseDuration,
		MaxPhaseDuration:     DefaultMaxPhaseDuration,
		MinInFlight:          DefaultMinInFlight,
		MaxInFlight:          DefaultMaxInFlightPerClient,
		MinEventInterval:     DefaultMinEventInterval,
		MaxEventInterval:     DefaultMaxEventInterval,
	}
}

func (c WorkloadConfig) ValidateBroadcast() error {
	if c.MinBroadcastInterval <= 0 {
		return errors.New(
			"minimum broadcast interval must be positive",
		)
	}

	if c.MaxBroadcastInterval < c.MinBroadcastInterval {
		return errors.New(
			"invalid broadcast interval range",
		)
	}

	return nil
}

func (c WorkloadConfig) ValidateEvents() error {
	switch {
	case c.MinEventInterval <= 0:
		return errors.New(
			"min event interval must be positive",
		)

	case c.MaxEventInterval < c.MinEventInterval:
		return errors.New(
			"invalid max event interval",
		)
	}

	return nil
}

func (c WorkloadConfig) Validate() error {
	switch {
	case c.MinClients <= 0:
		return errors.New("min clients must be positive")

	case c.MaxClients < c.MinClients:
		return errors.New("max clients must be >= min clients")

	case c.MinPhaseDuration <= 0:
		return errors.New("min phase duration must be positive")

	case c.MaxPhaseDuration < c.MinPhaseDuration:
		return errors.New("max phase duration must be >= min phase duration")
	case c.MinInFlight <= 0:
		return errors.New("min in-flight must be positive")

	case c.MaxInFlight < c.MinInFlight:
		return errors.New("invalid max in-flight")

	case c.MaxInFlight > DefaultMaxInFlight:
		return errors.New("max in-flight exceeds client limit")
	}

	return nil
}

func (c WorkloadConfig) ValidateCancellation() error {
	if !(c.CancellationRate >= 0 &&
		c.DelayedCallRate >= 0 &&
		c.CancellationRate+c.DelayedCallRate <= 1) {
		return errors.New("invalid request rates")
	}

	if c.MinCancelDelay <= 0 ||
		c.MaxCancelDelay < c.MinCancelDelay {
		return errors.New("invalid cancellation delay")
	}

	return nil
}
