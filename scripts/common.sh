#!/usr/bin/env bash

log_info() {
    printf '\033[36m[INFO]\033[0m %s\n' "$*"
}

log_success() {
    printf '\033[32m[OK]\033[0m %s\n' "$*"
}

log_warning() {
    printf '\033[33m[WARN]\033[0m %s\n' "$*"
}

log_error() {
    printf '\033[31m[ERROR]\033[0m %s\n' "$*" >&2
}

die() {
    log_error "$*"
    exit 1
}

has_command() {
    command -v "$1" >/dev/null 2>&1
}

version_at_least() {
    local current="$1"
    local required="$2"

    local -a current_parts
    local -a required_parts
    local i
    local a
    local b

    IFS='.' read -r -a current_parts <<< "$current"
    IFS='.' read -r -a required_parts <<< "$required"

    for i in 0 1 2; do
        a="${current_parts[$i]:-0}"
        b="${required_parts[$i]:-0}"

        if (( 10#$a > 10#$b )); then
            return 0
        fi

        if (( 10#$a < 10#$b )); then
            return 1
        fi
    done

    return 0
}

detect_os() {
    case "$(uname -s)" in
        Darwin) printf 'macos\n' ;;
        Linux)  printf 'linux\n' ;;
        *)      die "Unsupported operating system" ;;
    esac
}

detect_arch() {
    case "$(uname -m)" in
        arm64|aarch64) printf 'arm64\n' ;;
        x86_64|amd64)  printf 'amd64\n' ;;
        *)             die "Unsupported architecture" ;;
    esac
}

path_size() {
    local path="$1"
    local size

    if [[ ! -e "$path" ]]; then
        printf '%s\n' "-"
        return 0
    fi

    size="$(du -sh "$path" 2>/dev/null | awk '{print $1}')" ||
        size="-"

    printf '%s\n' "${size:--}"
}
