package realistic

import "testing"

func TestWorkloadGenerator_Deterministic(t *testing.T) {
	config := DefaultWorkloadConfig()

	first, err := NewWorkloadGenerator(config)
	if err != nil {
		t.Fatal(err)
	}

	second, err := NewWorkloadGenerator(config)
	if err != nil {
		t.Fatal(err)
	}

	for i := range 1000 {
		a := first.NextPhase()
		b := second.NextPhase()

		if a != b {
			t.Fatalf("phase %d: %v != %v", i, a, b)
		}
	}
}

func TestWorkloadGenerator_Bounds(t *testing.T) {
	config := DefaultWorkloadConfig()

	generator, err := NewWorkloadGenerator(config)
	if err != nil {
		t.Fatal(err)
	}

	for range 10000 {
		phase := generator.NextPhase()

		if phase.Clients < config.MinClients ||
			phase.Clients > config.MaxClients {
			t.Fatalf("invalid client count: %d", phase.Clients)
		}

		if phase.Duration < config.MinPhaseDuration ||
			phase.Duration > config.MaxPhaseDuration {
			t.Fatalf("invalid duration: %v", phase.Duration)
		}
	}
}

func TestPayloadGenerator_Deterministic(t *testing.T) {
	first := NewPayloadGenerator(DefaultSeed)
	second := NewPayloadGenerator(DefaultSeed)

	for i := range 1000 {
		a := first.NextSize()
		b := second.NextSize()

		if a != b {
			t.Fatalf("payload %d: %d != %d", i, a, b)
		}
	}
}

func TestPayloadGenerator_Bounds(t *testing.T) {
	generator := NewPayloadGenerator(DefaultSeed)

	for range 10000 {
		size := generator.NextSize()

		if size < MinPayloadSize || size > MaxPayloadSize {
			t.Fatalf("invalid payload size: %d", size)
		}
	}
}
