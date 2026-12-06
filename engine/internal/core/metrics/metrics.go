package core_metrics

type Metrics struct {
	acceptedConnections Counter
	rejectedConnections Counter
	closedConnections Counter
	activeConnections Gauge
}
