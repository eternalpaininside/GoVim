#!/usr/bin/env bash

verify_update_state() {
    local status_file="$STATE_DIR/install.status"
    local status

    [[ -f "$status_file" ]] ||
        die "GoVim is not installed"

    verify_install_paths

    status="$(cat "$status_file")"

    case "$status" in
        completed)
            ;;

        in_progress)
            die "Installation is incomplete. Run ./install.sh"
            ;;

        uninstalling)
            die "Uninstallation is incomplete. Run ./uninstall.sh"
            ;;

        uninstalled)
            die "GoVim is not installed"
            ;;

        *)
            die "Invalid installation state: $status"
            ;;
    esac
}

verify_update_configuration() {
    [[ -d "$CONFIG_DIR" && ! -L "$CONFIG_DIR" ]] ||
        die "Invalid configuration directory: $CONFIG_DIR"

    [[ -s "$CONFIG_DIR/init.lua" ]] ||
        die "Installed configuration is incomplete"

    [[ -s "$ROOT_DIR/init.lua" ]] ||
        die "Update configuration is incomplete"

    [[ -s "$ROOT_DIR/nvim-pack-lock.json" ]] ||
        die "Update plugin lockfile is missing"
}

print_update_plan() {
    printf '\n  Resources to update:\n\n'

    printf '    Configuration: %s\n' "$CONFIG_DIR"
    printf '    Plugins:       %s\n' "$DATA_DIR/site/pack"
    printf '    Parsers:       %s\n' "$DATA_DIR/site/parser"

    printf '\n  Resources to preserve:\n\n'

    printf '    User data:     %s\n' "$DATA_DIR"
    printf '    State:         %s\n' "$STATE_DIR"
    printf '    Launcher:      %s\n' "$BIN_DIR/govim"

    printf '\n'
}

confirm_update() {
    local answer

    read -r -p "Update GoVim? [y/N]: " answer ||
        die "Update cancelled"

    case "$answer" in
        y|Y|yes|YES)
            ;;
        *)
            die "Update cancelled"
            ;;
    esac
}

replace_update_configuration() {
    local staging_dir
    local file
    local directory

    verify_update_configuration

    staging_dir="$(mktemp -d "$CONFIG_HOME/.govim-update.XXXXXX")" ||
        die "Failed to create staging directory"

    progress_section "Configuration update" 1

    for file in "${CONFIG_FILES[@]}"; do
        if ! cp "$ROOT_DIR/$file" "$staging_dir/"; then
            rm -rf "$staging_dir"
            return 1
        fi
    done

    for directory in "${CONFIG_DIRECTORIES[@]}"; do
        if ! cp -R "$ROOT_DIR/$directory" "$staging_dir/"; then
            rm -rf "$staging_dir"
            return 1
        fi
    done

    if ! restore_resource \
        "Configuration" \
        "$staging_dir" \
        "$CONFIG_DIR" \
		"Updated"
    then
        rm -rf "$staging_dir"
        return 1
    fi

    rm -rf "$staging_dir"

    progress_summary "Configuration updated"
}

update_plugins() {
    local path="$DATA_DIR/site/pack"

    if [[ -L "$path" ]]; then
        log_error "Invalid plugins directory: $path"
        return 1
    fi

    rm -rf "$path" || return 1

    bootstrap_plugins
}

update_parsers() {
    local path="$DATA_DIR/site/parser"

    if [[ -L "$path" ]]; then
        log_error "Invalid parsers directory: $path"
        return 1
    fi

    rm -rf "$path" || return 1

    bootstrap_parsers
}

UPDATE_ROLLBACK_REQUIRED=0

update_cleanup() {
    local status=$?

    trap - EXIT
    trap '' INT TERM

    stop_active_process

    if (( UPDATE_ROLLBACK_REQUIRED == 1 )); then
        printf '\n'
        log_warning "Update failed. Restoring previous version"

        if rollback_update "$UPDATE_BACKUP_DIR"; then
            log_success "Previous version restored"
        else
            log_error "Rollback failed"
            printf '  Backup: %s\n' "$UPDATE_BACKUP_DIR"
            status=1
        fi

        if (( status == 0 )); then
            status=1
        fi
    fi

    release_install_lock

    exit "$status"
}

initialize_update_signals() {
    trap update_cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
}
