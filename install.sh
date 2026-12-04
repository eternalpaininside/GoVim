#!/usr/bin/env bash

set -euo pipefail
INSTALL_STARTED="$SECONDS"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "$ROOT_DIR/scripts/common.sh"
source "$ROOT_DIR/scripts/lock.sh"
source "$ROOT_DIR/scripts/signals.sh"
source "$ROOT_DIR/scripts/install-state.sh"
source "$ROOT_DIR/scripts/dependencies.sh"
source "$ROOT_DIR/scripts/versions.sh"
source "$ROOT_DIR/scripts/go-tools.sh"
source "$ROOT_DIR/scripts/bootstrap.sh"
source "$ROOT_DIR/scripts/progress.sh"
source "$ROOT_DIR/scripts/launcher.sh"
source "$ROOT_DIR/scripts/homebrew.sh"
source "$ROOT_DIR/scripts/healthcheck.sh"
source "$ROOT_DIR/scripts/environment.sh"
source "$ROOT_DIR/scripts/summary.sh"


APP_NAME="govim"

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"

CONFIG_DIR="$CONFIG_HOME/$APP_NAME"
DATA_DIR="$DATA_HOME/$APP_NAME"
STATE_DIR="$STATE_HOME/$APP_NAME"
CACHE_DIR="$CACHE_HOME/$APP_NAME"
BIN_DIR="${GOVIM_BIN_DIR:-$HOME/.local/bin}"

main() {
    local os
    local arch

    os="$(detect_os)"
    arch="$(detect_arch)"

	initialize_signals
	acquire_install_lock
	prepare_install_state
	progress_init

	progress_section "GoVim Installer"

	printf '  Platform:       %s / %s\n' "$os" "$arch"
	printf '  Configuration:  %s\n' "$CONFIG_DIR"

    log_success "Environment detected successfully"

	ensure_system_dependencies "$os"
	ensure_versions
	ensure_go_tools

	install_configuration

	bootstrap_plugins
	bootstrap_parsers
	bootstrap_mason
	
	install_launcher
	run_healthcheck

	configure_path

	complete_install_state
	print_installation_summary
}

main "$@"
