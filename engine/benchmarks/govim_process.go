package benchmarks

import (
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"syscall"
	"time"

	rpc "github.com/eternalpaininside/GoVim/engine/internal/core/transport/rpc"
)

type GoVimProcessTransport struct {
	serverCPU int
}

func NewGoVimProcess(
	serverCPU int,
) *GoVimProcessTransport {
	return &GoVimProcessTransport{
		serverCPU: serverCPU,
	}
}

func (t *GoVimProcessTransport) Name() string {
	return "govim-process"
}

func (t *GoVimProcessTransport) Start(
	config Config,
) (Server, error) {
	dir, err := os.MkdirTemp("/tmp", "gv-proc-")
	if err != nil {
		return nil, err
	}

	socketPath := filepath.Join(dir, "s.sock")

	cmd := exec.Command(
		"./echo-server",
		"-socket", socketPath,
		"-clients", strconv.Itoa(config.Clients),
	)

	cmd.Env = append(
		os.Environ(),
		fmt.Sprintf("GOMAXPROCS=%d", t.serverCPU),
	)

	cmd.Stderr = os.Stderr

	if err := cmd.Start(); err != nil {
		_ = os.RemoveAll(dir)
		return nil, err
	}

	server := &govimProcessServer{
		cmd:         cmd,
		dir:         dir,
		socketPath:  socketPath,
		payloadSize: config.PayloadSize,
		done:        make(chan struct{}),
	}

	go func() {
		server.waitErr = cmd.Wait()
		close(server.done)
	}()

	timer := time.NewTimer(3 * time.Second)
	defer timer.Stop()

	ticker := time.NewTicker(time.Millisecond)
	defer ticker.Stop()

	for {
		select {
		case <-server.done:
			_ = os.RemoveAll(dir)

			return nil, fmt.Errorf(
				"server stopped during startup: %v",
				server.waitErr,
			)

		case <-timer.C:
			_ = server.Close()

			return nil, errors.New(
				"server startup timeout",
			)

		case <-ticker.C:
			info, err := os.Stat(socketPath)

			if err == nil &&
				info.Mode()&os.ModeSocket != 0 {
				return server, nil
			}
		}
	}
}

type govimProcessServer struct {
	cmd         *exec.Cmd
	dir         string
	socketPath  string
	payloadSize int

	done    chan struct{}
	waitErr error
}

func (s *govimProcessServer) Dial() (Client, error) {
	return dialGoVim(
		s.socketPath,
		rpc.NewMethodID(1, 1),
		s.payloadSize,
	)
}

func (s *govimProcessServer) Close() error {
	_ = s.cmd.Process.Signal(syscall.SIGTERM)

	timer := time.NewTimer(5 * time.Second)
	defer timer.Stop()

	select {
	case <-s.done:
		return errors.Join(
			s.waitErr,
			os.RemoveAll(s.dir),
		)

	case <-timer.C:
		_ = s.cmd.Process.Kill()
		<-s.done

		return errors.Join(
			errors.New("server shutdown timeout"),
			s.waitErr,
			os.RemoveAll(s.dir),
		)
	}
}
