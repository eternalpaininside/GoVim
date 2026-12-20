package benchmarks

import (
	"bytes"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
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

func httpProtocols(mode string) (*http.Protocols, error) {
	protocols := new(http.Protocols)

	switch mode {
	case "http1", "https":
		protocols.SetHTTP1(true)

	case "http2":
		protocols.SetUnencryptedHTTP2(true)

	default:
		return nil, errors.New(
			"unsupported HTTP mode",
		)
	}

	return protocols, nil
}

func (t *HTTPTransport) Start(
	config Config,
) (Server, error) {
	protocols, err := httpProtocols(t.mode)
	if err != nil {
		return nil, err
	}

	server := httptest.NewUnstartedServer(
		http.HandlerFunc(httpEcho),
	)

	server.Config.Protocols = protocols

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
	protocols, err := httpProtocols(s.mode)
	if err != nil {
		return nil, err
	}

	transport := &http.Transport{
		Protocols: protocols,

		MaxIdleConns:        1,
		MaxIdleConnsPerHost: 1,
		MaxConnsPerHost:     1,

		DisableCompression: true,
	}

	if s.mode == "https" {
		base := s.server.Client().
			Transport.(*http.Transport)

		transport.TLSClientConfig = base.TLSClientConfig.Clone()
	}

	return &httpBenchmarkClient{
		client: &http.Client{
			Transport: transport,
		},
		url:       s.server.URL,
		closeIdle: transport.CloseIdleConnections,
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

	defer func() {
		_ = response.Body.Close()
	}()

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
