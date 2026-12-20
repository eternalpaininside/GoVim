package benchmarks

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"

	"github.com/graphql-go/graphql"
)

const graphqlEchoQuery = `
	query Echo($payload: String!) {
		echo(payload: $payload)
	}
`

type GraphQLTransport struct{}

func NewGraphQL() *GraphQLTransport {
	return &GraphQLTransport{}
}

func (t *GraphQLTransport) Name() string {
	return "graphql"
}

type graphqlRequest struct {
	Query     string            `json:"query"`
	Variables map[string]string `json:"variables"`
}

type graphqlResponse struct {
	Data struct {
		Echo string `json:"echo"`
	} `json:"data"`

	Errors []json.RawMessage `json:"errors"`
}

func newGraphQLSchema() (graphql.Schema, error) {
	query := graphql.NewObject(
		graphql.ObjectConfig{
			Name: "Query",

			Fields: graphql.Fields{
				"echo": &graphql.Field{
					Type: graphql.String,

					Args: graphql.FieldConfigArgument{
						"payload": &graphql.ArgumentConfig{
							Type: graphql.NewNonNull(
								graphql.String,
							),
						},
					},

					Resolve: func(
						params graphql.ResolveParams,
					) (any, error) {
						return params.Args["payload"], nil
					},
				},
			},
		},
	)

	return graphql.NewSchema(
		graphql.SchemaConfig{
			Query: query,
		},
	)
}

func (t *GraphQLTransport) Start(
	config Config,
) (Server, error) {
	schema, err := newGraphQLSchema()
	if err != nil {
		return nil, err
	}

	handler := http.HandlerFunc(
		func(
			w http.ResponseWriter,
			r *http.Request,
		) {
			var request graphqlRequest

			if err := json.NewDecoder(
				r.Body,
			).Decode(&request); err != nil {
				w.WriteHeader(
					http.StatusBadRequest,
				)
				return
			}

			variables := make(
				map[string]any,
				len(request.Variables),
			)

			for key, value := range request.Variables {
				variables[key] = value
			}

			result := graphql.Do(
				graphql.Params{
					Schema:         schema,
					RequestString:  request.Query,
					VariableValues: variables,
					Context:        r.Context(),
				},
			)

			w.Header().Set(
				"Content-Type",
				"application/json",
			)

			_ = json.NewEncoder(w).Encode(
				result,
			)
		},
	)

	server := httptest.NewServer(handler)

	return &graphqlServer{
		server:      server,
		payloadSize: config.PayloadSize,
	}, nil
}

type graphqlServer struct {
	server      *httptest.Server
	payloadSize int
}

func (s *graphqlServer) Dial() (Client, error) {
	transport := &http.Transport{
		MaxIdleConns:        1,
		MaxIdleConnsPerHost: 1,
		MaxConnsPerHost:     1,
		DisableCompression:  true,
	}

	return &graphqlClient{
		client: &http.Client{
			Transport: transport,
		},

		transport: transport,
		url:       s.server.URL,

		request: graphqlRequest{
			Query: graphqlEchoQuery,
			Variables: make(
				map[string]string,
				1,
			),
		},

		response: make(
			[]byte,
			s.payloadSize,
		),
	}, nil
}

func (s *graphqlServer) Close() error {
	s.server.Close()
	return nil
}

type graphqlClient struct {
	client    *http.Client
	transport *http.Transport
	url       string

	request  graphqlRequest
	response []byte
	buffer   bytes.Buffer
}

func (c *graphqlClient) RoundTrip(
	payload []byte,
) ([]byte, error) {
	c.request.Variables["payload"] = base64.StdEncoding.EncodeToString(
		payload,
	)

	c.buffer.Reset()

	if err := json.NewEncoder(
		&c.buffer,
	).Encode(&c.request); err != nil {
		return nil, err
	}

	response, err := c.client.Post(
		c.url,
		"application/json",
		&c.buffer,
	)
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

	var result graphqlResponse

	if err := json.NewDecoder(
		response.Body,
	).Decode(&result); err != nil {
		return nil, err
	}

	if _, err := io.Copy(
		io.Discard,
		response.Body,
	); err != nil {
		return nil, err
	}

	if len(result.Errors) != 0 {
		return nil, errors.New(
			"graphql request failed",
		)
	}

	if base64.StdEncoding.DecodedLen(
		len(result.Data.Echo),
	) > cap(c.response)+2 {
		return nil, errors.New(
			"invalid response size",
		)
	}

	decoded, err := base64.StdEncoding.AppendDecode(
		c.response[:0],
		[]byte(result.Data.Echo),
	)
	if err != nil {
		return nil, err
	}

	c.response = decoded

	return c.response, nil
}

func (c *graphqlClient) Close() error {
	c.transport.CloseIdleConnections()
	return nil
}
