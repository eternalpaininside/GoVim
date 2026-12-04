#!/usr/bin/env bash

install_launcher() {
    local launcher="$BIN_DIR/govim"

    progress_section "GoVim launcher" 1

    mkdir -p "$BIN_DIR"

    if [[ -e "$launcher" || -L "$launcher" ]]; then
        die "Launcher already exists: $launcher"
    fi

    cat > "$launcher" <<'EOF'
#!/usr/bin/env bash

set -euo pipefail

export NVIM_APPNAME=govim

go_bin="$(go env GOBIN)"

if [[ -z "$go_bin" ]]; then
    gopath="$(go env GOPATH)"
    go_bin="${gopath%%:*}/bin"
fi

export PATH="$go_bin:$PATH"

exec nvim "$@"
EOF

    chmod +x "$launcher"

	progress_installed \
		"govim" \
		"$(progress_size "$launcher")" \
		"$(progress_duration "$((SECONDS - PROGRESS_STARTED))")"

	progress_summary "Launcher installed"
}
