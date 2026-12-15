package benchmarks

import (
	"bytes"
	"context"
	"crypto/tls"
	"errors"
	"io"
	"net"
	"net/http"
	"net/http/httptest"

	"golang.org/x/net/http2"
	"golang.org/x/net/http2/h2c"
)

type HTTPTransport struct {
	mode string
}

func NewHTTP() *HTTPTransport {
	return &HTTPTransport{
		mode: "http1",
	}
}

func NewHTTP2() *HTTPTransport {
	return &HTTPTransport{
		mode: "http2",
	}
}

func NewHTTPS() *HTTPTransport {
	return &HTTPTransport{
		mode: "https",
	}
}

func (t *HTTPTransport) Name() string {
	return t.mode
}

func httpEcho(
	w http.ResponseWriter,
	r *http.Request,
) {
	if r.Method != http.MethodPost {
		w.WriteHeader(
			http.StatusMethodNotAllowed,
		)
		return
	}

	payload, err := io.ReadAll(r.Body)
	if err != nil {
		w.WriteHeader(
			http.StatusBadRequest,
		)
		return
	}

	w.Header().Set(
		"Content-Type",
		"application/octet-stream",
	)

	_, _ = w.Write(payload)
}

func (t *HTTPTransport) Start(
	config Config,
) (Server, error) {
	var handler http.Handler = http.HandlerFunc(
		httpEcho,
	)

	if t.mode == "http2" {
		handler = h2c.NewHandler(
			handler,
			&http2.Server{},
		)
	}

	server := httptest.NewUnstartedServer(
		handler,
	)

	if t.mode == "https" {
		server.EnableHTTP2 = false
		server.StartTLS()
	} else {
		server.Start()
	}

	return &httpBenchmarkServer{
		server:      server,
		mode:        t.mode,
		payloadSize: config.PayloadSize,
	}, nil
}

type httpBenchmarkServer struct {
	server      *httptest.Server
	mode        string
	payloadSize int
}

func (s *httpBenchmarkServer) Dial() (Client, error) {
	var (
		transport http.RoundTripper
		closeIdle func()
	)

	switch s.mode {
	case "http1", "https":
		tr := &http.Transport{
			MaxIdleConns:        1,
			MaxIdleConnsPerHost: 1,
			MaxConnsPerHost:     1,

			ForceAttemptHTTP2:  false,
			DisableCompression: true,
		}

		if s.mode == "https" {
			base := s.server.Client().
				Transport.(*http.Transport)

			tr.TLSClientConfig =
				base.TLSClientConfig.Clone()
		}

		transport = tr
		closeIdle = tr.CloseIdleConnections

	case "http2":
		tr := &http2.Transport{
			AllowHTTP:          true,
			DisableCompression: true,

			DialTLSContext: func(
				ctx context.Context,
				network string,
				address string,
				_ *tls.Config,
			) (net.Conn, error) {
				dialer := net.Dialer{}

				return dialer.DialContext(
					ctx,
					network,
					address,
				)
			},
		}

		transport = tr
		closeIdle = tr.CloseIdleConnections

	default:
		return nil, errors.New(
			"unsupported HTTP mode",
		)
	}

	return &httpBenchmarkClient{
		client: &http.Client{
			Transport: transport,
		},
		url:       s.server.URL,
		closeIdle: closeIdle,
		response:  make([]byte, s.payloadSize),
		mode:      s.mode,
	}, nil
}

func (s *httpBenchmarkServer) Close() error {
	s.server.Close()
	return nil
}

type httpBenchmarkClient struct {
	client    *http.Client
	url       string
	closeIdle func()
	response  []byte
	mode      string
}

func (c *httpBenchmarkClient) RoundTrip(
	payload []byte,
) ([]byte, error) {
	request, err := http.NewRequest(
		http.MethodPost,
		c.url,
		bytes.NewReader(payload),
	)
	if err != nil {
		return nil, err
	}

	request.Header.Set(
		"Content-Type",
		"application/octet-stream",
	)

	response, err := c.client.Do(request)
	if err != nil {
		return nil, err
	}

	defer response.Body.Close()

	if response.StatusCode != http.StatusOK {
		return nil, errors.New(
			"invalid HTTP status",
		)
	}

	if c.mode == "http2" &&
		response.ProtoMajor != 2 {
		return nil, errors.New(
			"expected HTTP/2",
		)
	}

	if c.mode != "http2" &&
		response.ProtoMajor != 1 {
		return nil, errors.New(
			"expected HTTP/1.x",
		)
	}

	if _, err := io.ReadFull(
		response.Body,
		c.response,
	); err != nil {
		return nil, err
	}

	if _, err := io.Copy(
		io.Discard,
		response.Body,
	); err != nil {
		return nil, err
	}

	return c.response, nil
}

func (c *httpBenchmarkClient) Close() error {
	c.closeIdle()
	return nil
}
