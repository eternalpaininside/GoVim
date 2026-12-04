#!/usr/bin/env bash

UNINSTALL_PURGE=0

parse_uninstall_arguments() {
    case "${1:-}" in
        "")
            ;;
        --purge)
            UNINSTALL_PURGE=1
            ;;
        *)
            die "Unknown argument: $1"
            ;;
    esac

    if (( $# > 1 )); then
        die "Too many arguments"
    fi
}

verify_uninstall_state() {
    local status_file="$STATE_DIR/install.status"
    local status

    [[ -f "$status_file" ]] ||
        die "GoVim installation not found"

    verify_install_paths

    status="$(cat "$status_file")"

    case "$status" in
        completed|in_progress|uninstalling|uninstalled)
            ;;
        *)
            die "Invalid installation state: $status"
            ;;
    esac
}

verify_uninstall_paths() {
    local path
    local physical
    local parent
    local resolved=()
    local i
    local j

    for path in \
        "$CONFIG_DIR" \
        "$DATA_DIR" \
        "$STATE_DIR" \
        "$CACHE_DIR" \
        "$BIN_DIR/govim"
    do
        [[ "$path" == /* ]] ||
            die "Path must be absolute: $path"

        [[ ! -L "$path" ]] ||
            die "Symbolic link is not allowed: $path"

        parent="$(dirname "$path")"

        [[ -d "$parent" ]] ||
            die "Parent directory is missing: $parent"

        physical="$(cd -P "$parent" && pwd -P)" ||
            die "Unable to resolve path: $path"

        physical="${physical%/}/$(basename "$path")"

        case "$physical" in
            /|"$HOME"|"$ROOT_DIR")
                die "Unsafe path: $physical"
                ;;
        esac

        case "$ROOT_DIR/" in
            "$physical/"*)
                die "Path contains source repository: $physical"
                ;;
        esac

        resolved+=("$physical")
    done

    for ((i = 0; i < ${#resolved[@]}; i++)); do
        for ((j = i + 1; j < ${#resolved[@]}; j++)); do
            case "${resolved[$i]}/" in
                "${resolved[$j]}/"*)
                    die "Installation paths overlap"
                    ;;
            esac

            case "${resolved[$j]}/" in
                "${resolved[$i]}/"*)
                    die "Installation paths overlap"
                    ;;
            esac
        done
    done
}

verify_uninstall_launcher() {
    local launcher="$BIN_DIR/govim"

    if [[ ! -e "$launcher" && ! -L "$launcher" ]]; then
        return 0
    fi

    [[ -f "$launcher" && ! -L "$launcher" ]] ||
        die "Invalid launcher: $launcher"

    cmp -s "$launcher" <(launcher_content) ||
        die "Existing launcher differs: $launcher"
}

print_uninstall_plan() {
    printf '\n  Resources to remove:\n\n'

    printf '    Configuration: %s\n' "$CONFIG_DIR"
    printf '    Cache:         %s\n' "$CACHE_DIR"
    printf '    Launcher:      %s\n' "$BIN_DIR/govim"

    if (( UNINSTALL_PURGE == 1 )); then
        printf '    Data:          %s\n' "$DATA_DIR"
        printf '    State:         %s\n' "$STATE_DIR"
    else
        printf '\n  Resources to preserve:\n\n'

        printf '    Data:          %s\n' "$DATA_DIR"
        printf '    State:         %s\n' "$STATE_DIR"
    fi

    printf '\n'
}

confirm_uninstall() {
    local answer

    read -r -p "Uninstall GoVim? [y/N]: " answer ||
        answer="n"

    case "$answer" in
        y|Y|yes|YES)
            ;;
        *)
            die "Uninstallation cancelled"
            ;;
    esac
}

remove_uninstall_resource() {
    local name="$1"
    local path="$2"

    local started="$SECONDS"
    local size

    if [[ ! -e "$path" && ! -L "$path" ]]; then
        progress_complete "$name" "Skipped"
        return 0
    fi

    size="$(progress_size "$path")"

    if ! rm -rf -- "$path"; then
        progress_row "$name" "Failed"
        die "Failed to remove: $path"
    fi

    progress_complete \
        "$name" \
        "Removed" \
        "$size" \
        "$(progress_duration "$((SECONDS - started))")"
}

uninstall_resources() {
    local total=3

    if (( UNINSTALL_PURGE == 1 )); then
        total=5
    fi

    progress_section "Removing GoVim" "$total"

    remove_uninstall_resource \
        "Configuration" "$CONFIG_DIR"

    remove_uninstall_resource \
        "Cache" "$CACHE_DIR"

    remove_uninstall_resource \
        "Launcher" "$BIN_DIR/govim"

    if (( UNINSTALL_PURGE == 1 )); then
        remove_uninstall_resource \
            "Data" "$DATA_DIR"

        remove_uninstall_resource \
            "State" "$STATE_DIR"
    fi

    progress_summary "Resources removed"
}
