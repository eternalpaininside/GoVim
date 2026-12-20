package benchmarks

import (
	"fmt"
	"testing"
)

func BenchmarkGoVimProcess(b *testing.B) {
	for _, serverCPU := range []int{1, 3} {
		for _, clients := range []int{1, 32} {
			b.Run(
				fmt.Sprintf(
					"ServerCPU=%d/Clients=%d",
					serverCPU,
					clients,
				),
				func(b *testing.B) {
					runRoundTrip(
						b,
						NewGoVimProcess(serverCPU),
						Config{
							PayloadSize: 64,
							Clients:     clients,
						},
					)
				},
			)
		}
	}
}
