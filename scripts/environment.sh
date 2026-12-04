#!/usr/bin/env bash

PATH_CONFIGURED=0
PATH_UPDATED=0
PATH_CONFIG_FILE=""

path_contains_bin() {
    case ":$PATH:" in
        *":$BIN_DIR:"*) return 0 ;;
        *) return 1 ;;
    esac
}

resolve_shell_config() {
    case "${SHELL##*/}" in
        zsh)
            printf '%s\n' "${ZDOTDIR:-$HOME}/.zshrc"
            ;;

        bash)
            printf '%s\n' "$HOME/.bashrc"
            ;;

        *)
            return 1
            ;;
    esac
}

configure_path() {
    local answer
    local config_file
    local path_entry

    progress_section "Environment setup" 1

    if path_contains_bin; then
        PATH_CONFIGURED=1

        progress_complete \
            "PATH configuration" "Verified"

        progress_summary "Environment ready"
        return 0
    fi

    if ! config_file="$(resolve_shell_config)"; then
        log_warning "Unsupported shell: ${SHELL:-unknown}"

        progress_complete \
            "PATH configuration" "Skipped"

        progress_summary "Environment checked"
        return 0
    fi

    log_warning "$BIN_DIR is not in PATH"

    printf '  Shell config: %s\n\n' "$config_file"

    read -r -p "Add GoVim to PATH? [y/N]: " answer ||
        answer="n"

    case "$answer" in
        y|Y|yes|YES) ;;
        *)
            progress_complete \
                "PATH configuration" "Skipped"

            progress_summary "Environment checked"
            return 0
            ;;
    esac

    printf -v path_entry \
        'export PATH=%q:"$PATH"' "$BIN_DIR"

    if [[ ! -f "$config_file" ]] ||
        ! grep -Fxq -- "$path_entry" "$config_file"; then

        printf '\n# GoVim launcher\n%s\n' \
            "$path_entry" >> "$config_file"

        PATH_UPDATED=1
    fi

    PATH_CONFIG_FILE="$config_file"
    PATH_CONFIGURED=1

    export PATH="$BIN_DIR:$PATH"

    progress_complete \
        "PATH configuration" "Verified"

    progress_summary "Environment ready"
}
