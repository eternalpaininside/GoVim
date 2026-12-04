#!/usr/bin/env bash

set -euo pipefail

INSTALL_STARTED="$SECONDS"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "$ROOT_DIR/scripts/common.sh"
source "$ROOT_DIR/scripts/paths.sh"
source "$ROOT_DIR/scripts/lock.sh"
source "$ROOT_DIR/scripts/install-state.sh"
source "$ROOT_DIR/scripts/progress.sh"
source "$ROOT_DIR/scripts/update.sh"
source "$ROOT_DIR/scripts/backup.sh"
source "$ROOT_DIR/scripts/rollback.sh"
source "$ROOT_DIR/scripts/bootstrap.sh"


main() {
    trap release_install_lock EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM

    acquire_install_lock

    verify_update_state
    verify_update_configuration

    print_update_plan
    confirm_update

    log_success "Update confirmed"
	create_update_backup
}

main "$@"
