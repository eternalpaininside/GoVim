#!/usr/bin/env bash

load_homebrew_environment() {
    local brew_path

    for brew_path in \
        /opt/homebrew/bin/brew \
        /usr/local/bin/brew
    do
        if [[ -x "$brew_path" ]]; then
            eval "$("$brew_path" shellenv)"
            return 0
        fi
    done

    return 1
}

ensure_homebrew() {
    local answer

    if has_command brew; then
        return 0
    fi

    if load_homebrew_environment; then
        return 0
    fi

    log_warning "Homebrew is not installed"

    read -r -p "Install Homebrew? [y/N]: " answer ||
        die "Installation cancelled"

    case "$answer" in
        y|Y|yes|YES) ;;
        *) die "Homebrew installation cancelled" ;;
    esac

    local installer

    installer="$(curl -fsSL \
        https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" ||
        die "Failed to download Homebrew installer"

    /bin/bash -c "$installer" ||
        die "Failed to install Homebrew"

    load_homebrew_environment ||
        die "Unable to load Homebrew environment"

    has_command brew ||
        die "Homebrew is not available after installation"

    log_success "Homebrew installed successfully"
}
