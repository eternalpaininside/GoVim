package core_transport_request

import (
	"context"
	"errors"
	"sync"
	"testing"
	"time"
)

func newTestManager(
	t *testing.T,
	limit int64,
	timeout time.Duration,
) *Manager {
	t.Helper()

	m, err := NewManager(RequestConfig{
		MaxConcurrentRequests: limit,
		DefaultTimeout:        timeout,
	})
	if err != nil {
		t.Fatal(err)
	}

	return m
}

func assertManagerIdle(t *testing.T, m *Manager) {
	t.Helper()

	if active := m.Active(); active != 0 {
		t.Errorf("active = %d, want 0", active)
	}

	if count := m.Count(); count != 0 {
		t.Errorf("count = %d, want 0", count)
	}

	if available := m.Available(); available != m.Limit() {
		t.Errorf(
			"available = %d, want %d",
			available,
			m.Limit(),
		)
	}

	if active := m.Metrics().Active; active != 0 {
		t.Errorf("metrics active = %d, want 0", active)
	}
}

func waitManagerSignal(
	t *testing.T,
	ch <-chan struct{},
) {
	t.Helper()

	select {
	case <-ch:
	case <-time.After(5 * time.Second):
		t.Fatal("waiting for signal timed out")
	}
}

func TestManager_ConcurrentExecution(t *testing.T) {
	const (
		limit    = 16
		rejected = 128
	)

	m := newTestManager(t, limit, 0)

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	started := make(chan struct{}, limit)
	release := make(chan struct{})

	var wg sync.WaitGroup

	handler := func(ctx context.Context, _ []byte) ([]byte, error) {
		started <- struct{}{}

		select {
		case <-release:
			return nil, nil
		case <-ctx.Done():
			return nil, ctx.Err()
		}
	}

	for i := range limit {
		wg.Go(func() {
			_, err := m.Execute(ctx, ID{
				ConnectionID: 1,
				RequestID:    uint64(i + 1),
			}, nil, HandleFunc(handler))
			if err != nil {
				t.Errorf("execute: %v", err)
			}
		})
	}

	for range limit {
		waitManagerSignal(t, started)
	}

	if active := m.Active(); active != limit {
		t.Errorf("active = %d, want %d", active, limit)
	}

	unexpectedHandler := func(_ context.Context, _ []byte) ([]byte, error) {
		t.Error("rejected handler was executed")
		return nil, nil
	}

	_, err := m.Execute(ctx, ID{
		ConnectionID: 1,
		RequestID:    1,
	}, nil, HandleFunc(unexpectedHandler))

	if !errors.Is(err, ErrDuplicateRequest) {
		t.Errorf("expected duplicate error, got %v", err)
	}

	var rejectedWG sync.WaitGroup

	for i := range rejected {
		rejectedWG.Go(func() {
			_, err := m.Execute(ctx, ID{
				ConnectionID: 2,
				RequestID:    uint64(i + 1),
			}, nil, HandleFunc(unexpectedHandler))

			if !errors.Is(err, ErrOverloaded) {
				t.Errorf("expected overload, got %v", err)
			}
		})
	}

	rejectedWG.Wait()

	close(release)
	wg.Wait()

	assertManagerIdle(t, m)

	s := m.Metrics()

	if s.Received != limit+rejected+1 ||
		s.Started != limit ||
		s.Completed != limit ||
		s.Rejected != rejected+1 ||
		s.Duplicates != 1 ||
		s.Overloaded != rejected ||
		s.Peak != limit ||
		s.Failed != 0 ||
		s.Cancelled != 0 ||
		s.TimedOut != 0 ||
		s.TotalExecutionTime <= 0 {
		t.Errorf("unexpected metrics: %+v", s)
	}
}

func TestManager_CancelConnection(t *testing.T) {
	const requests = 16

	m := newTestManager(t, requests*2, 0)

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	started := make(chan struct{}, requests*2)
	results := make(chan error, requests*2)

	handler := func(ctx context.Context, _ []byte) ([]byte, error) {
		started <- struct{}{}

		<-ctx.Done()

		return nil, ctx.Err()
	}

	for connectionID := uint64(1); connectionID <= 2; connectionID++ {
		for i := range requests {
			go func(connectionID uint64, requestID uint64) {
				_, err := m.Execute(ctx, ID{
					ConnectionID: connectionID,
					RequestID:    requestID,
				}, nil, HandleFunc(handler))

				results <- err
			}(connectionID, uint64(i+1))
		}
	}

	for range requests * 2 {
		waitManagerSignal(t, started)
	}

	m.CancelConnection(1)

	waitCancelled := func(count int) {
		t.Helper()

		for range count {
			select {
			case err := <-results:
				if !errors.Is(err, context.Canceled) {
					t.Errorf("expected cancellation, got %v", err)
				}
			case <-time.After(5 * time.Second):
				t.Fatal("request was not cancelled")
			}
		}
	}

	waitCancelled(requests)

	if active := m.Active(); active != requests {
		t.Errorf("active = %d, want %d", active, requests)
	}

	if count := m.Count(); count != requests {
		t.Errorf("count = %d, want %d", count, requests)
	}

	m.CancelConnection(2)

	waitCancelled(requests)

	assertManagerIdle(t, m)

	s := m.Metrics()

	if s.Cancelled != requests*2 ||
		s.Started != requests*2 ||
		s.Completed != 0 ||
		s.Failed != 0 {
		t.Errorf("unexpected metrics: %+v", s)
	}
}

func TestManager_Timeout(t *testing.T) {
	m := newTestManager(
		t,
		1,
		100*time.Millisecond,
	)

	expired := make(chan struct{})
	release := make(chan struct{})
	result := make(chan error, 1)

	var once sync.Once

	unblock := func() {
		once.Do(func() {
			close(release)
		})
	}

	defer unblock()
	go func() {
		_, err := m.Execute(
			context.Background(),
			ID{
				ConnectionID: 1,
				RequestID:    1,
			},
			nil,
			HandleFunc(func(ctx context.Context, _ []byte) ([]byte, error) {
				<-ctx.Done()

				close(expired)

				<-release

				return nil, ctx.Err()
			}),
		)

		result <- err
	}()

	waitManagerSignal(t, expired)

	if active := m.Active(); active != 1 {
		t.Errorf("active = %d, want 1", active)
	}

	_, err := m.Execute(
		context.Background(),
		ID{
			ConnectionID: 2,
			RequestID:    1,
		},
		nil,
		HandleFunc(func(context.Context, []byte) ([]byte, error) {
			t.Error("handler must not be executed")
			return nil, nil
		}),
	)

	if !errors.Is(err, ErrOverloaded) {
		t.Errorf("expected overload, got %v", err)
	}

	select {
	case err := <-result:
		t.Fatalf("request returned prematurely: %v", err)
	default:
	}

	unblock()

	select {
	case err := <-result:
		if !errors.Is(err, context.DeadlineExceeded) {
			t.Errorf("expected deadline exceeded, got %v", err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("request did not finish")
	}

	assertManagerIdle(t, m)

	s := m.Metrics()

	if s.TimedOut != 1 ||
		s.Rejected != 1 ||
		s.Overloaded != 1 ||
		s.Completed != 0 ||
		s.Started != 1 {
		t.Errorf("unexpected metrics: %+v", s)
	}
}

func TestManager_FailedExecution(t *testing.T) {
	m := newTestManager(t, 1, 0)

	ctx := context.Background()

	id := ID{
		ConnectionID: 1,
		RequestID:    1,
	}

	expected := errors.New("handler error")

	_, err := m.Execute(
		ctx, id, nil,
		HandleFunc(func(context.Context, []byte) ([]byte, error) {
			return nil, expected
		}),
	)

	if !errors.Is(err, expected) {
		t.Errorf("expected handler error, got %v", err)
	}

	assertManagerIdle(t, m)

	func() {
		defer func() {
			if recovered := recover(); recovered != expected {
				t.Errorf("unexpected panic: %v", recovered)
			}
		}()

		_, _ = m.Execute(
			ctx, id, nil,
			HandleFunc(func(context.Context, []byte) ([]byte, error) {
				panic(expected)
			}),
		)
	}()

	assertManagerIdle(t, m)

	// Проверяем повторное использование ID и слота.
	_, err = m.Execute(
		ctx, id, nil,
		HandleFunc(func(context.Context, []byte) ([]byte, error) {
			return nil, nil
		}),
	)
	if err != nil {
		t.Errorf("execute after panic: %v", err)
	}

	assertManagerIdle(t, m)

	s := m.Metrics()

	if s.Received != 3 ||
		s.Started != 3 ||
		s.Failed != 2 ||
		s.Completed != 1 ||
		s.Rejected != 0 ||
		s.Peak != 1 {
		t.Errorf("unexpected metrics: %+v", s)
	}
}
