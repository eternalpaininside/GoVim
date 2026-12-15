package benchmarks

type Client interface {
	RoundTrip(payload []byte) ([]byte, error)
	Close() error
}

type Server interface {
	Dial() (Client, error)
	Close() error
}

type Transport interface {
	Name() string
	Start(config Config) (Server, error)
}
