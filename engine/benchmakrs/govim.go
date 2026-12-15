package benchmarks

import (
	"context"
	"errors"
	"fmt"
	"net"
	"os"
	"path/filepath"
	"time"

	core_logger "github.com/eternalpaininside/GoVim/engine/internal/core/logger"
	protocol "github.com/eternalpaininside/GoVim/engine/internal/core/protocol"
	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
	unix "github.com/eternalpaininside/GoVim/engine/internal/core/transport/unix"

	"go.uber.org/zap"
)

type GoVimTransport struct{}

func NewGoVim() *GoVimTransport {
	return &GoVimTransport{}
}

func (t *GoVimTransport) Name() string {
	return "govim"
}

func (t *GoVimTransport) Start(
	config Config,
) (Server, error) {
	dir, err := os.MkdirTemp("/tmp", "gv-bench-")
	if err != nil {
		return nil, err
	}

	router := rpc.NewRouter()
	method := rpc.NewMethodID(1, 1)

	if err := router.Register(
		method,
		func(
			_ context.Context,
			payload []byte,
		) ([]byte, error) {
			return payload, nil
		},
	); err != nil {
		_ = os.RemoveAll(dir)
		return nil, err
	}

	logger := &core_logger.Logger{
		Logger: zap.NewNop(),
	}

	server, err := unix.NewServer(
		unix.Config{
			SocketPath: filepath.Join(dir, "s.sock"),

			MaxConnections:        config.Clients,
			MaxConcurrentRequests: int64(config.Clients),

			OutBoundQueueCapacity: 64,

			RequestTimeout:  0,
			ReadTimeout:     0,
			EventTimeout:    10 * time.Second,
			WriteTimeout:    5 * time.Second,
			ShutdownTimeout: 5 * time.Second,
		},
		logger,
		router,
	)
	if err != nil {
		_ = os.RemoveAll(dir)
		return nil, err
	}

	ctx, cancel := context.WithCancel(
		context.Background(),
	)

	s := &govimServer{
		server:      server,
		cancel:      cancel,
		done:        make(chan error, 1),
		dir:         dir,
		method:      method,
		payloadSize: config.PayloadSize,
	}

	go func() {
		s.done <- server.Run(ctx)
	}()

	timer := time.NewTimer(3 * time.Second)
	defer timer.Stop()

	ticker := time.NewTicker(time.Millisecond)
	defer ticker.Stop()

	for !server.IsRunning() {
		select {
		case err := <-s.done:
			cancel()
			_ = os.RemoveAll(dir)

			if err == nil {
				err = errors.New("server stopped during startup")
			}

			return nil, err

		case <-timer.C:
			_ = s.Close()
			return nil, errors.New("server startup timeout")

		case <-ticker.C:
		}
	}

	return s, nil
}

type govimServer struct {
	server      *unix.UnixServer
	cancel      context.CancelFunc
	done        chan error
	dir         string
	method      rpc.MethodID
	payloadSize int
}

func dialGoVim(
	socketPath string,
	method rpc.MethodID,
	payloadSize int,
) (Client, error) {
	conn, err := net.DialTimeout(
		"unix",
		socketPath,
		time.Second,
	)
	if err != nil {
		return nil, err
	}

	payload := make(
		[]byte,
		rpc.MethodIDSize+payloadSize,
	)

	message, err := protocol.NewMessage(
		protocol.TypeRequest,
		0,
		payload,
	)
	if err != nil {
		_ = conn.Close()
		return nil, err
	}

	return &govimClient{
		conn:    conn,
		reader:  protocol.NewReader(conn),
		writer:  protocol.NewWriter(conn),
		method:  method,
		request: message,
	}, nil
}

func (s *govimServer) Dial() (Client, error) {
	return dialGoVim(
		s.server.SocketPath(),
		s.method,
		s.payloadSize,
	)
}

func (s *govimServer) Close() error {
	s.cancel()

	select {
	case err := <-s.done:
		return errors.Join(
			err,
			os.RemoveAll(s.dir),
		)

	case <-time.After(5 * time.Second):
		return errors.New("server shutdown timeout")
	}
}

type govimClient struct {
	conn   net.Conn
	reader *protocol.ProtocolReader
	writer *protocol.ProtocolWriter

	method    rpc.MethodID
	requestID uint32

	request  *protocol.Message
	response protocol.Message
}

func (c *govimClient) RoundTrip(
	payload []byte,
) ([]byte, error) {
	if len(payload) != len(c.request.Payload)-rpc.IdentifierSize {
		return nil, errors.New("invalid payload size")
	}

	c.requestID++
	c.request.Header.RequestID = c.requestID

	err := rpc.EncodeInto(
		c.request.Payload,
		rpc.Call{
			ID:      c.method,
			Payload: payload,
		},
	)
	if err != nil {
		return nil, err
	}

	if err := c.writer.WriteMessage(
		c.request,
	); err != nil {
		return nil, err
	}

	if err := c.reader.ReadMessageInto(
		&c.response,
	); err != nil {
		return nil, err
	}

	if c.response.Header.Type != protocol.TypeResponse ||
		c.response.Header.RequestID != c.requestID {
		return nil, errors.New("invalid response header")
	}

	response, err := rpc.DecodeResponse(
		c.response.Payload,
	)
	if err != nil {
		return nil, err
	}

	if !response.IsSuccess() {
		return nil, fmt.Errorf(
			"RPC request failed: status=%d, payload=%q",
			response.Status,
			response.Payload,
		)
	}

	return response.Payload, nil
}

func (c *govimClient) Close() error {
	return c.conn.Close()
}
