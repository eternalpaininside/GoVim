#!/usr/bin/env bash

CONFIG_FILES=(
    init.lua
    nvim-pack-lock.json
)

CONFIG_DIRECTORIES=(
    lua
    lsp
    after
)

install_configuration() {
    local file
    local directory
    local staging_dir

    printf '\n'
    log_info "Installing GoVim configuration"

    if [[ -e "$CONFIG_DIR" || -L "$CONFIG_DIR" ]]; then
        die "Configuration already exists: $CONFIG_DIR"
    fi

    for file in "${CONFIG_FILES[@]}"; do
        if [[ ! -f "$ROOT_DIR/$file" ]]; then
            die "Missing configuration file: $file"
        fi
    done

    for directory in "${CONFIG_DIRECTORIES[@]}"; do
        if [[ ! -d "$ROOT_DIR/$directory" ]]; then
            die "Missing configuration directory: $directory"
        fi
    done

    mkdir -p "$CONFIG_HOME"

    staging_dir="$(mktemp -d "$CONFIG_HOME/.govim-install.XXXXXX")"

    for file in "${CONFIG_FILES[@]}"; do
        if ! cp "$ROOT_DIR/$file" "$staging_dir/"; then
            rm -rf "$staging_dir"
            die "Failed to copy $file"
        fi

        log_success "Copied $file"
    done

    for directory in "${CONFIG_DIRECTORIES[@]}"; do
        if ! cp -R "$ROOT_DIR/$directory" "$staging_dir/"; then
            rm -rf "$staging_dir"
            die "Failed to copy $directory"
        fi

        log_success "Copied $directory/"
    done

    if ! mv "$staging_dir" "$CONFIG_DIR"; then
        rm -rf "$staging_dir"
        die "Failed to install configuration"
    fi

    log_success "Configuration installed: $CONFIG_DIR"
}
