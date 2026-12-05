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
    jq
)

brew_package() {
    case "$1" in
        nvim) printf 'neovim\n' ;;
        rg)   printf 'ripgrep\n' ;;
        *)    printf '%s\n' "$1" ;;
    esac
}

report_missing_linux_dependencies() {
    local dependency

    printf '\n'
    log_warning "Install the following dependencies manually:"

    for dependency in "${SYSTEM_DEPENDENCIES[@]}"; do
        if ! has_command "$dependency"; then
            printf '  - %s\n' "$dependency"
        fi
    done

    printf '\n'
    printf '  Neovim >= %s\n' "$MIN_NVIM_VERSION"
    printf '  Go     >= %s\n' "$MIN_GO_VERSION"
    printf '\n'

    die "Install missing dependencies and run the installer again"
}

ensure_system_dependencies() {
    local os="$1"
    local dependency
    local package
    local answer
    local missing=0

    progress_section \
        "System dependencies" \
        "${#SYSTEM_DEPENDENCIES[@]}"

    for dependency in "${SYSTEM_DEPENDENCIES[@]}"; do
        if ! has_command "$dependency"; then
            missing=$((missing + 1))
        fi
    done

    if (( missing > 0 )); then
        log_warning "Missing dependencies: $missing"

		if  [[ "$os" == "linux" ]]; then
			report_missing_linux_dependencies
		fi

        read -r -p "Install missing dependencies? [y/N]: " answer

        case "$answer" in
            y|Y|yes|YES) ;;
            *) die "Installation cancelled" ;;
        esac

        case "$os" in
            macos)
				ensure_homebrew
				;;
            *)
                die "Unsupported operating system"
                ;;
        esac

        printf '\n'
    fi

    for dependency in "${SYSTEM_DEPENDENCIES[@]}"; do
        if has_command "$dependency"; then
            progress_skip "$dependency"
            continue
        fi

        if [[ "$dependency" == "cc" ]]; then
            die "Install Xcode Command Line Tools: xcode-select --install"
        fi

        package="$(brew_package "$dependency")"

        progress_run \
            "$dependency" \
            "$(brew --cellar)/$package" \
            brew install "$package" ||
            die "Failed to install $package"

        has_command "$dependency" ||
            die "$dependency is not available after installation"
    done

    progress_summary "System dependencies ready"
}
