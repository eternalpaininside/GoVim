#!/usr/bin/env bash

set -euo pipefail
INSTALL_STARTED="$SECONDS"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "$ROOT_DIR/scripts/common.sh"
source "$ROOT_DIR/scripts/paths.sh"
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
