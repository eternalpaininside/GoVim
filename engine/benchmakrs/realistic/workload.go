package realistic

import (
	"math/rand"
	"time"
)

type WorkloadPhase struct {
	Clients  int
	Duration time.Duration
}

type WorkloadGenerator struct {
	config WorkloadConfig
	rng    *rand.Rand
}

func NewWorkloadGenerator(
	config WorkloadConfig,
) (*WorkloadGenerator, error) {
	if err := config.Validate(); err != nil {
		return nil, err
	}

	return &WorkloadGenerator{
		config: config,
		rng:    rand.New(rand.NewSource(config.Seed)),
	}, nil
}

func (g *WorkloadGenerator) NextPhase() WorkloadPhase {
	return WorkloadPhase{
		Clients:  g.nextClients(),
		Duration: g.nextDuration(),
	}
}

func (g *WorkloadGenerator) nextClients() int {
	return g.config.MinClients + g.rng.Intn(
		g.config.MaxClients-g.config.MinClients+1,
	)
}

func (g *WorkloadGenerator) nextDuration() time.Duration {
	return g.config.MinPhaseDuration + time.Duration(
		g.rng.Int63n(
			int64(g.config.MaxPhaseDuration-
				g.config.MinPhaseDuration)+1,
		),
	)
}

type PayloadGenerator struct {
	rng *rand.Rand
}

func NewPayloadGenerator(seed int64) *PayloadGenerator {
	return &PayloadGenerator{
		rng: rand.New(rand.NewSource(seed)),
	}
}

func (g *PayloadGenerator) NextSize() int {
	switch value := g.rng.Intn(100); {
	case value < 60:
		return g.randomRange(MinPayloadSize, 512)

	case value < 90:
		return g.randomRange(513, 16*1024)

	default:
		return g.randomRange(16*1024+1, MaxPayloadSize)
	}
}

func (g *PayloadGenerator) randomRange(min, max int) int {
	return min + g.rng.Intn(max-min+1)
}
