#!/usr/bin/env bash

SYSTEM_DEPENDENCIES=(
    git
    nvim
    go
    rg
    fzf
    curl
    tar
    unzip
    cc
    tree-sitter
)

check_dependencies() {
    local dependency

    MISSING_DEPENDENCIES=()

    for dependency in "${SYSTEM_DEPENDENCIES[@]}"; do
        if has_command "$dependency"; then
            log_success "$dependency"
        else
            log_warning "$dependency is missing"
            MISSING_DEPENDENCIES+=("$dependency")
        fi
    done
}

brew_package() {
    case "$1" in
        nvim) printf 'neovim\n' ;;
        rg)   printf 'ripgrep\n' ;;
        *)    printf '%s\n' "$1" ;;
    esac
}

install_macos_dependencies() {
    local dependency
    local package

    if ! has_command brew; then
        die "Homebrew is required: https://brew.sh"
    fi

    for dependency in "${MISSING_DEPENDENCIES[@]}"; do
        if [[ "$dependency" == "cc" ]]; then
            die "Install Xcode Command Line Tools: xcode-select --install"
        fi

        package="$(brew_package "$dependency")"

        log_info "Installing $package"

        brew install "$package" ||
            die "Failed to install $package"
    done
}

ensure_system_dependencies() {
    local os="$1"
    local answer

    printf '\n'
    log_info "Checking system dependencies"
    printf '\n'

    check_dependencies

    if [[ ${#MISSING_DEPENDENCIES[@]} -eq 0 ]]; then
        log_success "All system dependencies are installed"
        return 0
    fi

    printf '\n'
    log_warning "Missing dependencies: ${#MISSING_DEPENDENCIES[@]}"

    read -r -p "Install missing dependencies? [y/N]: " answer

    case "$answer" in
        y|Y|yes|YES) ;;
        *) die "Installation cancelled" ;;
    esac

    case "$os" in
        macos)
            install_macos_dependencies
            ;;
        linux)
            die "Automatic installation on Linux is not implemented yet"
            ;;
        *)
            die "Unsupported operating system"
            ;;
    esac

    printf '\n'

    check_dependencies

    if [[ ${#MISSING_DEPENDENCIES[@]} -ne 0 ]]; then
        die "Some dependencies are still missing"
    fi

    log_success "All system dependencies are installed"
}
