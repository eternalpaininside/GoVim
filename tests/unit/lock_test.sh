#!/usr/bin/env bash

source "$ROOT_DIR/scripts/common.sh"
source "$ROOT_DIR/scripts/lock.sh"

prepare_lock_test() {
    STATE_DIR="$(mktemp -d "$TEST_ROOT/lock.XXXXXX")/state"

    INSTALL_LOCK=""
    INSTALL_LOCK_ACQUIRED=0
}

test_lock_acquire() (
    prepare_lock_test

    acquire_install_lock || return 1

    [[ -d "${STATE_DIR}.lock" ]] &&
    [[ "$INSTALL_LOCK_ACQUIRED" -eq 1 ]]
)

test_lock_pid() (
    prepare_lock_test

    acquire_install_lock || return 1

    assert_equal "$$" "$(cat "$INSTALL_LOCK/pid")"
)

test_lock_release() (
    prepare_lock_test

    acquire_install_lock || return 1
    release_install_lock || return 1

    [[ ! -e "$INSTALL_LOCK" ]] &&
    [[ "$INSTALL_LOCK_ACQUIRED" -eq 0 ]]
)

test_lock_reacquire() (
    prepare_lock_test

    acquire_install_lock || return 1
    release_install_lock || return 1
    acquire_install_lock || return 1

    [[ -d "$INSTALL_LOCK" ]] &&
    [[ "$INSTALL_LOCK_ACQUIRED" -eq 1 ]]
)

test_active_lock() (
    prepare_lock_test

    acquire_install_lock || return 1

    local output

    if output="$(
        acquire_install_lock 2>&1
    )"; then
        return 1
    fi

    [[ "$output" == *"Installation is locked"* ]] &&
    [[ -d "$INSTALL_LOCK" ]] &&
    assert_equal "$$" "$(cat "$INSTALL_LOCK/pid")"
)

test_stale_lock() (
    prepare_lock_test

    mkdir -p "${STATE_DIR}.lock" || return 1

    printf '999999999\n' > "${STATE_DIR}.lock/pid"

    local output

    if output="$(
        acquire_install_lock 2>&1
    )"; then
        return 1
    fi

    [[ "$output" == *"Possible stale installation lock"* ]] &&
    [[ -d "${STATE_DIR}.lock" ]]
)

test_lock_without_pid() (
    prepare_lock_test

    mkdir -p "${STATE_DIR}.lock" || return 1

    local output

    if output="$(
        acquire_install_lock 2>&1
    )"; then
        return 1
    fi

    [[ "$output" == *"Installation lock has no valid PID"* ]] &&
    [[ -d "${STATE_DIR}.lock" ]]
)

run_test "Acquire installation lock" \
    test_lock_acquire

run_test "Installation lock PID" \
    test_lock_pid

run_test "Release installation lock" \
    test_lock_release

run_test "Reacquire installation lock" \
    test_lock_reacquire

run_test "Reject active installation lock" \
    test_active_lock

run_test "Reject stale installation lock" \
    test_stale_lock

run_test "Reject installation lock without PID" \
    test_lock_without_pid
