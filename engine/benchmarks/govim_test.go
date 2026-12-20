package benchmarks

import "testing"

func BenchmarkGoVim(b *testing.B) {
	runTransportBenchmark(b, NewGoVim())
}
