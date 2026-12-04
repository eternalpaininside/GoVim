#!/usr/bin/env bash

INSTALL_RESUMING=0

write_install_state() {
    local status="$1"

    printf '%s\n' "$status" \
        > "$STATE_DIR/install.status.tmp"

    mv -f \
        "$STATE_DIR/install.status.tmp" \
        "$STATE_DIR/install.status"
}

prepare_install_state() {
    local status_file="$STATE_DIR/install.status"
    local status=""

    if [[ -f "$status_file" ]]; then
        status="$(cat "$status_file")"
    fi

    case "$status" in
        completed)
            die "GoVim is already installed"
            ;;

        in_progress)
            INSTALL_RESUMING=1
            log_warning "Resuming interrupted installation"
            ;;

        "")
            if [[ -e "$CONFIG_DIR" || -L "$CONFIG_DIR" ]]; then
                die "Existing configuration: $CONFIG_DIR"
            fi

            if [[ -e "$BIN_DIR/govim" || -L "$BIN_DIR/govim" ]]; then
                die "Existing launcher: $BIN_DIR/govim"
            fi

            write_install_state "in_progress"
            ;;

        *)
            die "Unknown installation state: $status"
            ;;
    esac
}

complete_install_state() {
    write_install_state "completed"
}
