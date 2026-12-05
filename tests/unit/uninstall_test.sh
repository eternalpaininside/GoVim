#!/usr/bin/env bash

source "$ROOT_DIR/scripts/common.sh"
source "$ROOT_DIR/scripts/install-state.sh"
source "$ROOT_DIR/scripts/progress.sh"
source "$ROOT_DIR/scripts/launcher.sh"
source "$ROOT_DIR/scripts/uninstall.sh"

prepare_uninstall_test() {
    local root

    root="$(mktemp -d "$TEST_ROOT/uninstall.XXXXXX")" ||
        return 1

    CONFIG_DIR="$root/config"
    DATA_DIR="$root/data"
    STATE_DIR="$root/state"
    CACHE_DIR="$root/cache"
    BIN_DIR="$root/bin"

    UNINSTALL_PURGE=0

    mkdir -p \
        "$CONFIG_DIR" \
        "$DATA_DIR" \
        "$STATE_DIR" \
        "$CACHE_DIR" \
        "$BIN_DIR" || return 1

    printf 'configuration\n' > "$CONFIG_DIR/init.lua"
    printf 'history\n' > "$DATA_DIR/history.json"
    printf 'cache\n' > "$CACHE_DIR/cache"

    launcher_content > "$BIN_DIR/govim" ||
        return 1

    write_install_paths || return 1
    write_install_state completed || return 1

    progress_init
}

test_default_uninstall_arguments() (
    UNINSTALL_PURGE=0

    parse_uninstall_arguments || return 1

    [[ "$UNINSTALL_PURGE" -eq 0 ]]
)

test_purge_argument() (
    UNINSTALL_PURGE=0

    parse_uninstall_arguments --purge || return 1

    [[ "$UNINSTALL_PURGE" -eq 1 ]]
)

test_invalid_uninstall_argument() (
    local output

    if output="$(parse_uninstall_arguments --invalid 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"Unknown argument"* ]]
)

test_valid_uninstall_paths() (
    prepare_uninstall_test || return 1

    verify_uninstall_paths
)

test_relative_uninstall_path() (
    prepare_uninstall_test || return 1

    CONFIG_DIR="relative/path"

    local output

    if output="$(verify_uninstall_paths 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"Path must be absolute"* ]]
)

test_overlapping_uninstall_paths() (
    prepare_uninstall_test || return 1

    CACHE_DIR="$DATA_DIR/cache"

    local output

    if output="$(verify_uninstall_paths 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"Installation paths overlap"* ]]
)

test_uninstall_symlink() (
    prepare_uninstall_test || return 1

    local target="$DATA_DIR/protected"

    mkdir -p "$target" || return 1
    touch "$target/important"

    rm -rf "$CONFIG_DIR"
    ln -s "$target" "$CONFIG_DIR" || return 1

    local output

    if output="$(verify_uninstall_paths 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"Symbolic link is not allowed"* ]] &&
    [[ -f "$target/important" ]]
)

test_uninstall_home_protection() (
    prepare_uninstall_test || return 1

    CONFIG_DIR="$HOME"

    local output

    if output="$(verify_uninstall_paths 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"Unsafe path"* ]]
)

test_valid_uninstall_launcher() (
    prepare_uninstall_test || return 1

    verify_uninstall_launcher
)

test_modified_uninstall_launcher() (
    prepare_uninstall_test || return 1

    printf 'custom launcher\n' > "$BIN_DIR/govim"

    local output

    if output="$(verify_uninstall_launcher 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"Existing launcher differs"* ]] &&
    assert_equal "custom launcher" \
        "$(cat "$BIN_DIR/govim")"
)

test_standard_uninstall() (
    prepare_uninstall_test || return 1

    verify_uninstall_state || return 1
    verify_uninstall_paths || return 1
    verify_uninstall_launcher || return 1

    uninstall_resources >/dev/null || return 1

    [[ ! -e "$CONFIG_DIR" ]] &&
    [[ ! -e "$CACHE_DIR" ]] &&
    [[ ! -e "$BIN_DIR/govim" ]] &&
    [[ -d "$STATE_DIR" ]] &&
    assert_equal "history" \
        "$(cat "$DATA_DIR/history.json")"
)

test_purge_uninstall() (
    prepare_uninstall_test || return 1

    UNINSTALL_PURGE=1

    verify_uninstall_state || return 1
    verify_uninstall_paths || return 1
    verify_uninstall_launcher || return 1

    uninstall_resources >/dev/null || return 1

    [[ ! -e "$CONFIG_DIR" ]] &&
    [[ ! -e "$CACHE_DIR" ]] &&
    [[ ! -e "$BIN_DIR/govim" ]] &&
    [[ ! -e "$DATA_DIR" ]] &&
    [[ ! -e "$STATE_DIR" ]]
)

test_cancel_uninstall() (
    prepare_uninstall_test || return 1

    local output

    if output="$(confirm_uninstall <<< "n" 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"Uninstallation cancelled"* ]] &&
    [[ -f "$CONFIG_DIR/init.lua" ]] &&
    [[ -f "$DATA_DIR/history.json" ]] &&
    [[ -f "$BIN_DIR/govim" ]]
)

run_test "Default uninstall arguments" \
    test_default_uninstall_arguments

run_test "Parse purge argument" \
    test_purge_argument

run_test "Reject invalid uninstall argument" \
    test_invalid_uninstall_argument

run_test "Validate uninstall paths" \
    test_valid_uninstall_paths

run_test "Reject relative uninstall path" \
    test_relative_uninstall_path

run_test "Reject overlapping uninstall paths" \
    test_overlapping_uninstall_paths

run_test "Reject uninstall symlink" \
    test_uninstall_symlink

run_test "Protect home directory" \
    test_uninstall_home_protection

run_test "Validate uninstall launcher" \
    test_valid_uninstall_launcher

run_test "Protect modified launcher" \
    test_modified_uninstall_launcher

run_test "Standard uninstall preserves user data" \
    test_standard_uninstall

run_test "Purge removes all GoVim resources" \
    test_purge_uninstall

run_test "Cancel uninstallation" \
    test_cancel_uninstall
