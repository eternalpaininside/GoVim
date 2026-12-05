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
source "$ROOT_DIR/scripts/signals.sh"
source "$ROOT_DIR/scripts/dependencies.sh"
source "$ROOT_DIR/scripts/versions.sh"
source "$ROOT_DIR/scripts/go-tools.sh"
source "$ROOT_DIR/scripts/healthcheck.sh"


main() {
    initialize_update_signals
    acquire_install_lock

    verify_update_state
    verify_update_configuration

    print_update_plan
    confirm_update

    log_success "Update confirmed"

    progress_init

    local go_bin
    go_bin="$(resolve_go_bin)"
    export PATH="$go_bin:$PATH"

    create_update_backup

    UPDATE_ROLLBACK_REQUIRED=1

    replace_update_configuration ||
        die "Failed to update configuration"

    update_plugins ||
        die "Failed to update plugins"

    update_parsers ||
        die "Failed to update parsers"

    run_healthcheck

	UPDATE_ROLLBACK_REQUIRED=0

	printf '\n'
	progress_section "Backup maintenance"

	if ! prune_update_backups; then
		log_warning "Backup cleanup completed with errors"
	fi
    printf '\n'
    log_success "GoVim updated successfully"

    printf '\n'
    printf '  Backup:     %s\n' "$UPDATE_BACKUP_DIR"
    printf '  Total time: %s\n' \
        "$(progress_duration "$((SECONDS - INSTALL_STARTED))")"
    printf '\n'
}

main "$@"
