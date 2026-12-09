package core_protocol

import (
	"fmt"
	"testing"
)

var benchmarkPayloadSizes = []int{
	0,
	128,
	1024,
	16 * 1024,
	256 * 1024,
	1024 * 1024,
}

func BenchmarkEncodeMessage(b *testing.B) {
	for _, size := range benchmarkPayloadSizes {
		b.Run(fmt.Sprintf("%dB", size), func(b *testing.B) {
			message, err := NewMessage(
				TypeRequest,
				1,
				make([]byte, size),
			)
			if err != nil {
				b.Fatal(err)
			}

			buf := make([]byte, HeaderSize+size)

			b.SetBytes(int64(len(buf)))
			b.ReportAllocs()

			for b.Loop() {
				if _, err := EncodeMessage(buf, message); err != nil {
					b.Fatal(err)
				}
			}
		})
	}
}

func BenchmarkDecodeMessage(b *testing.B) {
	for _, size := range benchmarkPayloadSizes {
		b.Run(fmt.Sprintf("%dB", size), func(b *testing.B) {
			message, err := NewMessage(
				TypeRequest,
				1,
				make([]byte, size),
			)
			if err != nil {
				b.Fatal(err)
			}

			buf := make([]byte, HeaderSize+size)

			if _, err := EncodeMessage(buf, message); err != nil {
				b.Fatal(err)
			}

			b.SetBytes(int64(len(buf)))
			b.ReportAllocs()

			for b.Loop() {
				if _, err := DecodeMessage(buf); err != nil {
					b.Fatal(err)
				}
			}
		})
	}
}
