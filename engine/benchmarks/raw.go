package benchmarks

import (
	"errors"
	"io"
	"net"
	"os"
	"path/filepath"
	"sync"
)

type RawTransport struct {
	network string
}

func NewRawUnix() *RawTransport {
	return &RawTransport{
		network: "unix",
	}
}

func NewRawTCP() *RawTransport {
	return &RawTransport{
		network: "tcp",
	}
}

func (t *RawTransport) Name() string {
	return "raw_" + t.network
}

func (t *RawTransport) Start(
	config Config,
) (Server, error) {
	var (
		address string
		dir     string
	)

	switch t.network {
	case "unix":
		var err error

		dir, err = os.MkdirTemp("/tmp", "gv-bench-")
		if err != nil {
			return nil, err
		}

		address = filepath.Join(dir, "server.sock")

	case "tcp":
		address = "127.0.0.1:0"

	default:
		return nil, errors.New("unsupported network")
	}

	listener, err := net.Listen(t.network, address)
	if err != nil {
		if dir != "" {
			_ = os.RemoveAll(dir)
		}

		return nil, err
	}

	server := &rawServer{
		network:     t.network,
		listener:    listener,
		dir:         dir,
		payloadSize: config.PayloadSize,
	}

	server.wg.Go(server.acceptLoop)

	return server, nil
}

type rawServer struct {
	network     string
	listener    net.Listener
	dir         string
	payloadSize int
	wg          sync.WaitGroup
}

func (s *rawServer) Dial() (Client, error) {
	conn, err := net.Dial(
		s.network,
		s.listener.Addr().String(),
	)
	if err != nil {
		return nil, err
	}

	return &rawClient{
		conn:     conn,
		response: make([]byte, s.payloadSize),
	}, nil
}

func (s *rawServer) Close() error {
	err := s.listener.Close()

	s.wg.Wait()

	if s.dir != "" {
		err = errors.Join(
			err,
			os.RemoveAll(s.dir),
		)
	}

	return err
}

func (s *rawServer) acceptLoop() {
	for {
		conn, err := s.listener.Accept()
		if err != nil {
			return
		}

		s.wg.Go(func() {
			s.serveConnection(conn)
		})
	}
}

func (s *rawServer) serveConnection(conn net.Conn) {
	defer func() {
		_ = conn.Close()
	}()

	buffer := make([]byte, s.payloadSize)

	for {
		if _, err := io.ReadFull(conn, buffer); err != nil {
			return
		}

		if err := writeFull(conn, buffer); err != nil {
			return
		}
	}
}

type rawClient struct {
	conn     net.Conn
	response []byte
}

func (c *rawClient) RoundTrip(
	payload []byte,
) ([]byte, error) {
	if len(payload) != len(c.response) {
		return nil, errors.New("invalid payload size")
	}

	if err := writeFull(c.conn, payload); err != nil {
		return nil, err
	}

	if _, err := io.ReadFull(
		c.conn,
		c.response,
	); err != nil {
		return nil, err
	}

	return c.response, nil
}

func (c *rawClient) Close() error {
	return c.conn.Close()
}

func writeFull(conn net.Conn, data []byte) error {
	for len(data) > 0 {
		n, err := conn.Write(data)
		if err != nil {
			return err
		}

		if n == 0 {
			return io.ErrShortWrite
		}

		data = data[n:]
	}

	return nil
}
