package benchmarks

type Config struct {
	PayloadSize int
	Clients     int
}

var payloadSizes = []int{
	64,
	1024,
	4096,
	65536,
}

var clientCounts = []int{
	1,
	8,
	16,
	32,
}

func configurations() []Config {
	configs := make(
		[]Config,
		0,
		len(payloadSizes)*len(clientCounts),
	)

	for _, size := range payloadSizes {
		for _, clients := range clientCounts {
			configs = append(configs, Config{
				PayloadSize: size,
				Clients:     clients,
			})
		}
	}

	return configs
}
