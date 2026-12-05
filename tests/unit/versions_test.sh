#!/usr/bin/env bash

source "$ROOT_DIR/scripts/versions.sh"

run_test "Extract Neovim version" \
    assert_equal "0.12.0" \
    "$(extract_version 'NVIM v0.12.0')"

run_test "Extract Neovim nightly version" \
    assert_equal "0.13.0" \
    "$(extract_version 'NVIM v0.13.0-dev')"

run_test "Extract Go version" \
    assert_equal "1.27.4" \
    "$(extract_version 'go version go1.27.4 darwin/arm64')"

run_test "Extract version without patch" \
    assert_equal "1.27" \
    "$(extract_version 'go version go1.27 linux/amd64')"

run_test "Invalid version output" \
    assert_equal "" \
    "$(extract_version 'unknown version')"
