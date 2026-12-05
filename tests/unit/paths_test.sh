#!/usr/bin/env bash

test_default_paths() (
    unset XDG_CONFIG_HOME
    unset XDG_DATA_HOME
    unset XDG_STATE_HOME
    unset XDG_CACHE_HOME
    unset GOVIM_BIN_DIR

    export HOME="$TEST_ROOT/home"

    source "$ROOT_DIR/scripts/paths.sh"

    assert_equal "$HOME/.config/govim" "$CONFIG_DIR" &&
    assert_equal "$HOME/.local/share/govim" "$DATA_DIR" &&
    assert_equal "$HOME/.local/state/govim" "$STATE_DIR" &&
    assert_equal "$HOME/.cache/govim" "$CACHE_DIR" &&
    assert_equal "$HOME/.local/bin" "$BIN_DIR"
)

test_custom_paths() (
    export XDG_CONFIG_HOME="$TEST_ROOT/config"
    export XDG_DATA_HOME="$TEST_ROOT/data"
    export XDG_STATE_HOME="$TEST_ROOT/state"
    export XDG_CACHE_HOME="$TEST_ROOT/cache"
    export GOVIM_BIN_DIR="$TEST_ROOT/bin"

    source "$ROOT_DIR/scripts/paths.sh"

    assert_equal "$TEST_ROOT/config/govim" "$CONFIG_DIR" &&
    assert_equal "$TEST_ROOT/data/govim" "$DATA_DIR" &&
    assert_equal "$TEST_ROOT/state/govim" "$STATE_DIR" &&
    assert_equal "$TEST_ROOT/cache/govim" "$CACHE_DIR" &&
    assert_equal "$TEST_ROOT/bin" "$BIN_DIR"
)

run_test "Default installation paths" \
    test_default_paths

run_test "Custom XDG installation paths" \
    test_custom_paths
