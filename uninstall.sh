#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "$ROOT_DIR/scripts/common.sh"
source "$ROOT_DIR/scripts/paths.sh"
source "$ROOT_DIR/scripts/lock.sh"
source "$ROOT_DIR/scripts/install-state.sh"
source "$ROOT_DIR/scripts/progress.sh"
source "$ROOT_DIR/scripts/launcher.sh"
source "$ROOT_DIR/scripts/uninstall.sh"

# TODO: need to check critical cases of uninstalling(ctrl-C, SIGTERM, SIGKILL...)
main() {
    local started="$SECONDS"

    parse_uninstall_arguments "$@"

    trap release_install_lock EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM

    verify_uninstall_paths

    acquire_install_lock

    verify_uninstall_state
    verify_uninstall_launcher

    print_uninstall_plan
    confirm_uninstall

    write_install_state "uninstalling"

    uninstall_resources

    if (( UNINSTALL_PURGE == 0 )); then
        write_install_state "uninstalled"
    fi

    printf '\n'

    if (( UNINSTALL_PURGE == 1 )); then
        log_success "GoVim completely removed"

        printf '\n'
        printf '  All GoVim resources removed\n'
    else
        log_success "GoVim uninstalled successfully"

        printf '\n  Preserved data:  %s\n' "$DATA_DIR"
        printf '  Preserved state: %s\n' "$STATE_DIR"
    fi

    printf '  Total time:      %s\n\n' \
        "$(progress_duration "$((SECONDS - started))")"
}

main "$@"
