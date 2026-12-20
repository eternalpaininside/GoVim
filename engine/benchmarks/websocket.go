package benchmarks

import (
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"

	"github.com/gorilla/websocket"
)

type WebSocketTransport struct{}

func NewWebSocket() *WebSocketTransport {
	return &WebSocketTransport{}
}

func (t *WebSocketTransport) Name() string {
	return "websocket"
}

func (t *WebSocketTransport) Start(
	config Config,
) (Server, error) {
	upgrader := websocket.Upgrader{
		ReadBufferSize:    4096,
		WriteBufferSize:   4096,
		EnableCompression: false,
	}

	handler := http.HandlerFunc(
		func(
			w http.ResponseWriter,
			r *http.Request,
		) {
			conn, err := upgrader.Upgrade(
				w,
				r,
				nil,
			)
			if err != nil {
				return
			}

			defer func() {
				_ = conn.Close()
			}()

			buffer := make(
				[]byte,
				config.PayloadSize,
			)

			for {
				kind, reader, err := conn.NextReader()
				if err != nil {
					return
				}

				if kind != websocket.BinaryMessage {
					return
				}

				if _, err := io.ReadFull(
					reader,
					buffer,
				); err != nil {
					return
				}

				if _, err := io.Copy(
					io.Discard,
					reader,
				); err != nil {
					return
				}

				if err := conn.WriteMessage(
					websocket.BinaryMessage,
					buffer,
				); err != nil {
					return
				}
			}
		},
	)

	server := httptest.NewServer(handler)

	return &websocketServer{
		server:      server,
		payloadSize: config.PayloadSize,
	}, nil
}

type websocketServer struct {
	server      *httptest.Server
	payloadSize int
}

func (s *websocketServer) Dial() (Client, error) {
	address := "ws" + strings.TrimPrefix(
		s.server.URL,
		"http",
	)

	dialer := websocket.Dialer{
		ReadBufferSize:    4096,
		WriteBufferSize:   4096,
		EnableCompression: false,
	}

	conn, response, err := dialer.Dial(
		address,
		nil,
	)
	if err != nil {
		if response != nil {
			_ = response.Body.Close()
		}

		return nil, err
	}

	return &websocketClient{
		conn: conn,
		response: make(
			[]byte,
			s.payloadSize,
		),
	}, nil
}

func (s *websocketServer) Close() error {
	s.server.Close()
	return nil
}

type websocketClient struct {
	conn     *websocket.Conn
	response []byte
}

func (c *websocketClient) RoundTrip(
	payload []byte,
) ([]byte, error) {
	if err := c.conn.WriteMessage(
		websocket.BinaryMessage,
		payload,
	); err != nil {
		return nil, err
	}

	kind, reader, err := c.conn.NextReader()
	if err != nil {
		return nil, err
	}

	if kind != websocket.BinaryMessage {
		return nil, errors.New(
			"invalid websocket message type",
		)
	}

	if _, err := io.ReadFull(
		reader,
		c.response,
	); err != nil {
		return nil, err
	}

	if _, err := io.Copy(
		io.Discard,
		reader,
	); err != nil {
		return nil, err
	}

	return c.response, nil
}

func (c *websocketClient) Close() error {
	return c.conn.Close()
}
