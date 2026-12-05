#!/usr/bin/env bash

source "$ROOT_DIR/scripts/common.sh"
source "$ROOT_DIR/scripts/install-state.sh"

prepare_state_test() {
    local root

    root="$(mktemp -d "$TEST_ROOT/state.XXXXXX")" ||
        return 1

    CONFIG_DIR="$root/config"
    DATA_DIR="$root/data"
    STATE_DIR="$root/state"
    CACHE_DIR="$root/cache"
    BIN_DIR="$root/bin"

    INSTALL_RESUMING=0

    mkdir -p "$STATE_DIR"
}

test_initial_state() (
    prepare_state_test || return 1
    prepare_install_state || return 1

    assert_equal "in_progress" \
        "$(cat "$STATE_DIR/install.status")" &&
    [[ -f "$STATE_DIR/install.paths" ]] &&
    [[ "$INSTALL_RESUMING" -eq 0 ]]
)

test_complete_state() (
    prepare_state_test || return 1
    prepare_install_state || return 1
    complete_install_state || return 1

    assert_equal "completed" \
        "$(cat "$STATE_DIR/install.status")"
)

test_resume_state() (
    prepare_state_test || return 1
    prepare_install_state || return 1

    INSTALL_RESUMING=0

    prepare_install_state || return 1

    [[ "$INSTALL_RESUMING" -eq 1 ]]
)

test_completed_installation() (
    prepare_state_test || return 1
    prepare_install_state || return 1
    complete_install_state || return 1

    local output

    if output="$(prepare_install_state 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"GoVim is already installed"* ]]
)

test_changed_install_paths() (
    prepare_state_test || return 1
    prepare_install_state || return 1

    CONFIG_DIR="${CONFIG_DIR}.changed"

    local output

    if output="$(prepare_install_state 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"Installation paths have changed"* ]]
)

test_missing_install_paths() (
    prepare_state_test || return 1

    write_install_state "in_progress" || return 1

    local output

    if output="$(prepare_install_state 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"metadata is missing"* ]]
)

test_existing_configuration() (
    prepare_state_test || return 1

    mkdir -p "$CONFIG_DIR" || return 1
    printf 'original\n' > "$CONFIG_DIR/init.lua"

    local output

    if output="$(prepare_install_state 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"Existing configuration"* ]] &&
    assert_equal "original" "$(cat "$CONFIG_DIR/init.lua")"
)

test_existing_launcher() (
    prepare_state_test || return 1

    mkdir -p "$BIN_DIR" || return 1
    printf 'original\n' > "$BIN_DIR/govim"

    local output

    if output="$(prepare_install_state 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"Existing launcher"* ]] &&
    assert_equal "original" "$(cat "$BIN_DIR/govim")"
)

test_incomplete_uninstallation() (
    prepare_state_test || return 1
    write_install_paths || return 1
    write_install_state "uninstalling" || return 1

    local output

    if output="$(prepare_install_state 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"Uninstallation is incomplete"* ]]
)

test_reinstallation() (
    prepare_state_test || return 1
    write_install_paths || return 1
    write_install_state "uninstalled" || return 1

    mkdir -p "$DATA_DIR" || return 1
    printf 'history\n' > "$DATA_DIR/history.json"

    prepare_install_state || return 1

    assert_equal "in_progress" \
        "$(cat "$STATE_DIR/install.status")" &&
    [[ "$INSTALL_RESUMING" -eq 1 ]] &&
    assert_equal "history" \
        "$(cat "$DATA_DIR/history.json")"
)

test_unknown_install_state() (
    prepare_state_test || return 1
    write_install_state "invalid" || return 1

    local output

    if output="$(prepare_install_state 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"Unknown installation state"* ]]
)

run_test "Initialize installation state" \
    test_initial_state

run_test "Complete installation state" \
    test_complete_state

run_test "Resume interrupted installation" \
    test_resume_state

run_test "Reject completed installation" \
    test_completed_installation

run_test "Reject changed installation paths" \
    test_changed_install_paths

run_test "Reject missing paths metadata" \
    test_missing_install_paths

run_test "Preserve existing configuration" \
    test_existing_configuration

run_test "Preserve existing launcher" \
    test_existing_launcher

run_test "Reject incomplete uninstallation" \
    test_incomplete_uninstallation

run_test "Reinstall with preserved data" \
    test_reinstallation

run_test "Reject unknown installation state" \
    test_unknown_install_state
