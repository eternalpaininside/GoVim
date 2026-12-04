#!/usr/bin/env bash

UNINSTALL_PURGE=0

parse_uninstall_arguments() {
    case "${1:-}" in
        "")
            ;;
        --purge)
            UNINSTALL_PURGE=1
            ;;
        *)
            die "Unknown argument: $1"
            ;;
    esac

    if (( $# > 1 )); then
        die "Too many arguments"
    fi
}

verify_uninstall_state() {
    local status_file="$STATE_DIR/install.status"
    local status

    [[ -f "$status_file" ]] ||
        die "GoVim installation not found"

    verify_install_paths

    status="$(cat "$status_file")"

    case "$status" in
        completed|in_progress)
            ;;
        *)
            die "Invalid installation state: $status"
            ;;
    esac
}

print_uninstall_plan() {
    printf '\n  Resources to remove:\n\n'

    printf '    Configuration: %s\n' "$CONFIG_DIR"
    printf '    Cache:         %s\n' "$CACHE_DIR"
    printf '    Launcher:      %s\n' "$BIN_DIR/govim"

    if (( UNINSTALL_PURGE == 1 )); then
        printf '    Data:          %s\n' "$DATA_DIR"
        printf '    State:         %s\n' "$STATE_DIR"
    else
        printf '\n  Resources to preserve:\n\n'

        printf '    Data:          %s\n' "$DATA_DIR"
        printf '    State:         %s\n' "$STATE_DIR"
    fi

    printf '\n'
}

confirm_uninstall() {
    local answer

    read -r -p "Uninstall GoVim? [y/N]: " answer ||
        answer="n"

    case "$answer" in
        y|Y|yes|YES)
            ;;
        *)
            die "Uninstallation cancelled"
            ;;
    esac
}
