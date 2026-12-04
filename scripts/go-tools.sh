#!/usr/bin/env bash

GO_TOOLS=(
    "gopls|golang.org/x/tools/gopls"
    "goimports|golang.org/x/tools/cmd/goimports"
    "gofumpt|mvdan.cc/gofumpt"
    "mockgen|go.uber.org/mock/mockgen"
    "benchstat|golang.org/x/perf/cmd/benchstat"
    "gotests|github.com/cweill/gotests/gotests"
    "impl|github.com/josharian/impl"
    "golangci-lint|github.com/golangci/golangci-lint/v2/cmd/golangci-lint"
)

resolve_go_bin() {
    local bin

    bin="$(go env GOBIN)"

    if [[ -z "$bin" ]]; then
        local gopath

        gopath="$(go env GOPATH)"
        bin="${gopath%%:*}/bin"
    fi

    printf '%s\n' "$bin"
}

ensure_go_tools() {
    local go_bin
    local entry
    local name
    local module

    go_bin="$(resolve_go_bin)"

    mkdir -p "$go_bin"

    export PATH="$go_bin:$PATH"

    printf '\n'
    log_info "Checking Go tools"
    log_info "Go binaries: $go_bin"
    printf '\n'

    for entry in "${GO_TOOLS[@]}"; do
        name="${entry%%|*}"
        module="${entry#*|}"

        if has_command "$name"; then
            log_success "$name"
            continue
        fi

        log_info "Installing $name"

        if ! GOBIN="$go_bin" go install "$module@latest"; then
            die "Failed to install $name"
        fi

        if ! has_command "$name"; then
            die "$name was installed but is not available"
        fi

        log_success "$name installed"
    done

    printf '\n'
    log_success "All Go tools are installed"
}
