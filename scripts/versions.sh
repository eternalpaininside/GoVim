#!/usr/bin/env bash

MIN_NVIM_VERSION="0.12.0"
MIN_GO_VERSION="1.27.0"

extract_version() {
    printf '%s\n' "$1" |
        awk '
            match($0, /[0-9]+\.[0-9]+(\.[0-9]+)?/) {
                print substr($0, RSTART, RLENGTH)
                exit
            }
        '
}

check_version() {
    local name="$1"
    local current="$2"
    local required="$3"

    [[ -n "$current" ]] ||
        die "Unable to determine $name version"

    if version_at_least "$current" "$required"; then
        progress_complete \
            "$name ($current)" "Verified"
    else
        progress_row \
            "$name ($current)" "Failed"

        die "$name >= $required is required"
    fi
}

ensure_versions() {
    local nvim_version
    local go_version

    progress_section "Version compatibility" 2

    nvim_version="$(extract_version "$(nvim --version)")"

    go_version="$(extract_version "$(go version)")"

    check_version \
        "Neovim" \
        "$nvim_version" \
        "$MIN_NVIM_VERSION"

    check_version \
        "Go" \
        "$go_version" \
        "$MIN_GO_VERSION"

    progress_summary "Versions verified"
}
