package benchmarks

import (
	"context"
	"errors"
	"net"
	"time"

	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/protobuf/types/known/wrapperspb"
)

const grpcEchoMethod = "/benchmark.EchoService/Echo"

type GRPCTransport struct {
	network string
}

func NewGRPCUnix() *GRPCTransport {
	return &GRPCTransport{
		network: "unix",
	}
}

func NewGRPCTCP() *GRPCTransport {
	return &GRPCTransport{
		network: "tcp",
	}
}

func (t *GRPCTransport) Name() string {
	return "grpc_" + t.network
}

type grpcEchoService interface {
	Echo(
		context.Context,
		*wrapperspb.BytesValue,
	) (*wrapperspb.BytesValue, error)
}

type grpcEchoHandler struct{}

func (h *grpcEchoHandler) Echo(
	_ context.Context,
	request *wrapperspb.BytesValue,
) (*wrapperspb.BytesValue, error) {
	return request, nil
}

func grpcHandleEcho(
	service any,
	ctx context.Context,
	decode func(any) error,
	interceptor grpc.UnaryServerInterceptor,
) (any, error) {
	request := new(wrapperspb.BytesValue)

	if err := decode(request); err != nil {
		return nil, err
	}

	handler := service.(grpcEchoService)

	if interceptor == nil {
		return handler.Echo(ctx, request)
	}

	info := &grpc.UnaryServerInfo{
		Server:     service,
		FullMethod: grpcEchoMethod,
	}

	return interceptor(
		ctx,
		request,
		info,
		func(
			ctx context.Context,
			request any,
		) (any, error) {
			return handler.Echo(
				ctx,
				request.(*wrapperspb.BytesValue),
			)
		},
	)
}

var grpcEchoDescriptor = grpc.ServiceDesc{
	ServiceName: "benchmark.EchoService",
	HandlerType: (*grpcEchoService)(nil),

	Methods: []grpc.MethodDesc{
		{
			MethodName: "Echo",
			Handler:    grpcHandleEcho,
		},
	},
}

func (t *GRPCTransport) Start(
	_ Config,
) (Server, error) {
	listener, cleanup, err := newListener(
		t.network,
	)
	if err != nil {
		return nil, err
	}

	server := grpc.NewServer()

	server.RegisterService(
		&grpcEchoDescriptor,
		&grpcEchoHandler{},
	)

	s := &grpcBenchmarkServer{
		server:   server,
		listener: listener,
		network:  t.network,
		cleanup:  cleanup,
		done:     make(chan error, 1),
	}

	go func() {
		s.done <- server.Serve(listener)
	}()

	return s, nil
}

type grpcBenchmarkServer struct {
	server   *grpc.Server
	listener net.Listener
	network  string
	cleanup  func() error
	done     chan error
}

func (s *grpcBenchmarkServer) Dial() (Client, error) {
	address := s.listener.Addr().String()

	conn, err := grpc.NewClient(
		"passthrough:///benchmark",
		grpc.WithTransportCredentials(
			insecure.NewCredentials(),
		),
		grpc.WithContextDialer(
			func(
				ctx context.Context,
				_ string,
			) (net.Conn, error) {
				dialer := net.Dialer{
					Timeout: time.Second,
				}

				return dialer.DialContext(
					ctx,
					s.network,
					address,
				)
			},
		),
	)
	if err != nil {
		return nil, err
	}

	return &grpcBenchmarkClient{
		conn: conn,
	}, nil
}

func (s *grpcBenchmarkServer) Close() error {
	s.server.Stop()

	err := <-s.done

	if errors.Is(err, grpc.ErrServerStopped) {
		err = nil
	}

	return errors.Join(
		err,
		s.cleanup(),
	)
}

type grpcBenchmarkClient struct {
	conn     *grpc.ClientConn
	request  wrapperspb.BytesValue
	response wrapperspb.BytesValue
}

func (c *grpcBenchmarkClient) RoundTrip(
	payload []byte,
) ([]byte, error) {
	c.request.Value = payload

	err := c.conn.Invoke(
		context.Background(),
		grpcEchoMethod,
		&c.request,
		&c.response,
	)
	if err != nil {
		return nil, err
	}

	return c.response.Value, nil
}

func (c *grpcBenchmarkClient) Close() error {
	return c.conn.Close()
}
