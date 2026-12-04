#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "$ROOT_DIR/scripts/common.sh"
source "$ROOT_DIR/scripts/dependencies.sh"
source "$ROOT_DIR/scripts/go-tools.sh"
source "$ROOT_DIR/scripts/bootstrap.sh"
source "$ROOT_DIR/scripts/progress.sh"


APP_NAME="govim"

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"

CONFIG_DIR="$CONFIG_HOME/$APP_NAME"
DATA_DIR="$DATA_HOME/$APP_NAME"
STATE_DIR="$STATE_HOME/$APP_NAME"
CACHE_DIR="$CACHE_HOME/$APP_NAME"
BIN_DIR="$HOME/.local/bin"

main() {
    local os
    local arch

    os="$(detect_os)"
    arch="$(detect_arch)"

	progress_init

    printf '\n'
    printf '========================================\n'
    printf '            GoVim Installer             \n'
    printf '========================================\n'
    printf '\n'

    log_info "Operating system: $os"
    log_info "Architecture: $arch"

    log_info "Configuration: $CONFIG_DIR"
    log_info "Data: $DATA_DIR"
    log_info "State: $STATE_DIR"
    log_info "Cache: $CACHE_DIR"
    log_info "Executables: $BIN_DIR"

    printf '\n'

    log_success "Environment detected successfully"
	ensure_system_dependencies "$os"
	ensure_go_tools
	install_configuration
}

main "$@"
