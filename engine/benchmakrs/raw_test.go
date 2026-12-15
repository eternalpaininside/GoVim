package benchmarks

import "testing"

func BenchmarkRawUnix(b *testing.B) {
	runTransportBenchmark(b, NewRawUnix())
}

func BenchmarkRawTCP(b *testing.B) {
	runTransportBenchmark(b, NewRawTCP())
}
