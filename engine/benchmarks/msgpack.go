package benchmarks

import (
	"bufio"
	"errors"
	"net"
	"sync"
	"time"

	"github.com/vmihailenco/msgpack/v5"
)

type MsgpackTransport struct{}

func NewMsgpack() *MsgpackTransport {
	return &MsgpackTransport{}
}

func (t *MsgpackTransport) Name() string {
	return "msgpack_rpc"
}

type msgpackRequest struct {
	//nolint:unused // Required by msgpack for array encoding.
	_msgpack struct{} `msgpack:",as_array"`

	Type   uint8
	ID     uint32
	Method string
	Params [][]byte
}

type msgpackResponse struct {
	//nolint:unused // Required by msgpack for array encoding.
	_msgpack struct{} `msgpack:",as_array"`

	Type   uint8
	ID     uint32
	Error  any
	Result []byte
}

func (t *MsgpackTransport) Start(
	_ Config,
) (Server, error) {
	listener, cleanup, err := newListener(
		"unix",
	)
	if err != nil {
		return nil, err
	}

	server := &msgpackServer{
		listener: listener,
		cleanup:  cleanup,
	}

	server.wg.Go(server.acceptLoop)

	return server, nil
}

type msgpackServer struct {
	listener net.Listener
	cleanup  func() error
	wg       sync.WaitGroup
}

func (s *msgpackServer) Dial() (Client, error) {
	conn, err := net.DialTimeout(
		"unix",
		s.listener.Addr().String(),
		time.Second,
	)
	if err != nil {
		return nil, err
	}

	writer := bufio.NewWriterSize(
		conn,
		64*1024+256,
	)

	return &msgpackClient{
		conn:    conn,
		writer:  writer,
		encoder: msgpack.NewEncoder(writer),
		decoder: msgpack.NewDecoder(conn),

		request: msgpackRequest{
			Type:   0,
			Method: "echo",
			Params: make([][]byte, 1),
		},
	}, nil
}

func (s *msgpackServer) Close() error {
	err := s.listener.Close()

	s.wg.Wait()

	return errors.Join(
		err,
		s.cleanup(),
	)
}

func (s *msgpackServer) acceptLoop() {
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

func (s *msgpackServer) serveConnection(
	conn net.Conn,
) {
	defer func() {
		_ = conn.Close()
	}()

	writer := bufio.NewWriterSize(
		conn,
		64*1024+256,
	)

	encoder := msgpack.NewEncoder(writer)
	decoder := msgpack.NewDecoder(conn)

	var request msgpackRequest

	response := msgpackResponse{
		Type: 1,
	}

	for {
		if err := decoder.Decode(
			&request,
		); err != nil {
			return
		}

		response.ID = request.ID
		response.Error = nil
		response.Result = nil

		switch {
		case request.Type != 0:
			response.Error = "invalid message type"

		case request.Method != "echo":
			response.Error = "method not found"

		case len(request.Params) != 1:
			response.Error = "invalid arguments"

		default:
			response.Result = request.Params[0]
		}

		if err := encoder.Encode(
			&response,
		); err != nil {
			return
		}

		if err := writer.Flush(); err != nil {
			return
		}
	}
}

type msgpackClient struct {
	conn    net.Conn
	encoder *msgpack.Encoder
	decoder *msgpack.Decoder

	request  msgpackRequest
	response msgpackResponse

	writer *bufio.Writer
}

func (c *msgpackClient) RoundTrip(
	payload []byte,
) ([]byte, error) {
	if err := c.conn.SetDeadline(
		time.Now().Add(5 * time.Second),
	); err != nil {
		return nil, err
	}

	c.request.ID++
	c.request.Params[0] = payload

	if err := c.encoder.Encode(&c.request); err != nil {
		return nil, err
	}

	if err := c.writer.Flush(); err != nil {
		return nil, err
	}

	if err := c.decoder.Decode(&c.response); err != nil {
		return nil, err
	}

	if c.response.Type != 1 ||
		c.response.ID != c.request.ID {
		return nil, errors.New("invalid response")
	}

	if c.response.Error != nil {
		return nil, errors.New("msgpack request failed")
	}

	return c.response.Result, nil
}

func (c *msgpackClient) Close() error {
	return c.conn.Close()
}
