#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "$ROOT_DIR/scripts/common.sh"
source "$ROOT_DIR/scripts/paths.sh"
source "$ROOT_DIR/scripts/lock.sh"
source "$ROOT_DIR/scripts/install-state.sh"
source "$ROOT_DIR/scripts/uninstall.sh"

main() {
    parse_uninstall_arguments "$@"

    trap release_install_lock EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM

    acquire_install_lock

    verify_uninstall_state

    print_uninstall_plan
    confirm_uninstall

    log_success "Uninstallation confirmed"
}

main "$@"
