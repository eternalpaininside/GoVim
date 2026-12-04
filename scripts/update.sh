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
