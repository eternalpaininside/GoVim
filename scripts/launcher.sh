#!/usr/bin/env bash

launcher_content() {
    cat <<'EOF'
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
}

install_launcher() {
    local launcher="$BIN_DIR/govim"
    local staging_file

    progress_section "GoVim launcher" 1

    mkdir -p "$BIN_DIR"

    if [[ -e "$launcher" || -L "$launcher" ]]; then
        if (( INSTALL_RESUMING != 1 )); then
            die "Launcher already exists: $launcher"
        fi

        if [[ -L "$launcher" || ! -f "$launcher" ]]; then
            die "Invalid launcher: $launcher"
        fi

        cmp -s "$launcher" <(launcher_content) ||
            die "Existing launcher differs: $launcher"

        chmod +x "$launcher" ||
            die "Failed to make launcher executable"

        progress_skip "govim"
        progress_summary "Launcher recovered"
        return 0
    fi

    staging_file="$(mktemp "$BIN_DIR/.govim.XXXXXX")"

	INSTALL_TEMP_PATH="$staging_file"

    if ! launcher_content > "$staging_file"; then
        rm -f "$staging_file"
        die "Failed to write launcher"
    fi

    if ! chmod +x "$staging_file"; then
        rm -f "$staging_file"
        die "Failed to make launcher executable"
    fi

    if ! ln "$staging_file" "$launcher"; then
        rm -f "$staging_file"
        die "Failed to install launcher"
    fi

    rm -f "$staging_file"
	INSTALL_TEMP_PATH=""

    progress_installed \
        "govim" \
        "$(progress_size "$launcher")" \
        "$(progress_duration "$((SECONDS - PROGRESS_STARTED))")"

    progress_summary "Launcher installed"
}
