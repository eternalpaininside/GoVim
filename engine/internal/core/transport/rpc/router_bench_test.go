package core_transport_rpc

import (
	"context"
	"testing"
)

func BenchmarkRouter_Resolve(b *testing.B) {
	router := NewRouter()
	method := NewMethodID(1, 1)

	err := router.Register(method,
		func(ctx context.Context, payload []byte) ([]byte, error) {
			return nil, nil
		},
	)
	if err != nil {
		b.Fatal(err)
	}

	b.ReportAllocs()

	for b.Loop() {
		router.Resolve(method)
	}
}

func BenchmarkRouter_Dispatch(b *testing.B) {
	router := NewRouter()
	method := NewMethodID(1, 1)
	ctx := context.Background()

	err := router.Register(method,
		func(ctx context.Context, payload []byte) ([]byte, error) {
			return payload, nil
		},
	)
	if err != nil {
		b.Fatal(err)
	}

	b.ReportAllocs()

	for b.Loop() {
		if _, err := router.Dispatch(
			ctx,
			method,
			nil,
		); err != nil {
			b.Fatal(err)
		}
	}
}

func BenchmarkRouter_ParallelDispatch(b *testing.B) {
	router := NewRouter()
	method := NewMethodID(1, 1)
	ctx := context.Background()

	err := router.Register(method,
		func(ctx context.Context, payload []byte) ([]byte, error) {
			return payload, nil
		},
	)
	if err != nil {
		b.Fatal(err)
	}

	b.ReportAllocs()
	b.ResetTimer()

	b.RunParallel(func(pb *testing.PB) {
		for pb.Next() {
			if _, err := router.Dispatch(
				ctx,
				method,
				nil,
			); err != nil {
				b.Fatal(err)
			}
		}
	})
}
