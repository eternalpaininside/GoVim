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

render_install_paths() {
    printf 'CONFIG_DIR=%q\n' "$CONFIG_DIR"
    printf 'DATA_DIR=%q\n' "$DATA_DIR"
    printf 'STATE_DIR=%q\n' "$STATE_DIR"
    printf 'CACHE_DIR=%q\n' "$CACHE_DIR"
    printf 'BIN_DIR=%q\n' "$BIN_DIR"
}

write_install_paths() {
    render_install_paths > "$STATE_DIR/install.paths.tmp"

    mv -f \
        "$STATE_DIR/install.paths.tmp" \
        "$STATE_DIR/install.paths"
}

verify_install_paths() {
    local paths_file="$STATE_DIR/install.paths"

    [[ -f "$paths_file" ]] ||
        die "Installation paths metadata is missing"

    if ! render_install_paths | cmp -s - "$paths_file"; then
        log_error "Installation paths have changed"

        printf '\n  Original installation paths:\n'
        cat "$paths_file"

        printf '\n  Current installation paths:\n'
        render_install_paths

        die "Restore original paths before resuming installation"
    fi
}

prepare_install_state() {
    local status_file="$STATE_DIR/install.status"
    local status=""

	mkdir -p "$STATE_DIR" ||
		die "Failed to create state directory: $STATE_DIR"

    if [[ -f "$status_file" ]]; then
        status="$(cat "$status_file")"
    fi

    case "$status" in
        completed)
            verify_install_paths

            die "GoVim is already installed"
            ;;

        in_progress)
            verify_install_paths

            INSTALL_RESUMING=1
            log_warning "Resuming interrupted installation"
            ;;

		uninstalling)
			verify_install_paths

			die "Uninstallation is incomplete. Run ./uninstall.sh"
			;;

		uninstalled)
			verify_install_paths

			if [[ -e "$CONFIG_DIR" || -L "$CONFIG_DIR" ]]; then
				die "Existing configuration: $CONFIG_DIR"
			fi

			if [[ -e "$BIN_DIR/govim" || -L "$BIN_DIR/govim" ]]; then
				die "Existing launcher: $BIN_DIR/govim"
			fi

			write_install_state "in_progress"

			INSTALL_RESUMING=1

			log_info "Reinstalling GoVim with preserved data"
			;;

        "")
            if [[ -e "$CONFIG_DIR" || -L "$CONFIG_DIR" ]]; then
                die "Existing configuration: $CONFIG_DIR"
            fi

            if [[ -e "$BIN_DIR/govim" || -L "$BIN_DIR/govim" ]]; then
                die "Existing launcher: $BIN_DIR/govim"
            fi

            write_install_paths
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
