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
	"yamlfmt|github.com/google/yamlfmt/cmd/yamlfmt"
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

    progress_section "Go tools" "${#GO_TOOLS[@]}"

    for entry in "${GO_TOOLS[@]}"; do
        name="${entry%%|*}"
        module="${entry#*|}"

        if has_command "$name"; then
            progress_skip "$name"
            continue
        fi

        progress_run \
            "$name" \
            "$go_bin/$name" \
            env GOBIN="$go_bin" \
            go install "$module@latest" ||
            die "Failed to install $name"

        has_command "$name" ||
            die "$name is not available after installation"
    done

    progress_summary "Go tools ready"
}
