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
