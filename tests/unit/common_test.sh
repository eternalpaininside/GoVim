#!/usr/bin/env bash

source "$ROOT_DIR/scripts/common.sh"

run_test "Existing command" \
    has_command bash

run_test "Missing command" \
    assert_false has_command govim_nonexistent_command

run_test "Equal versions" \
    version_at_least 1.27.0 1.27.0

run_test "Newer major version" \
    version_at_least 2.0.0 1.27.0

run_test "Newer minor version" \
    version_at_least 1.28.0 1.27.0

run_test "Newer patch version" \
    version_at_least 1.27.1 1.27.0

run_test "Older major version" \
    assert_false version_at_least 1.99.0 2.0.0

run_test "Older minor version" \
    assert_false version_at_least 1.26.9 1.27.0

run_test "Older patch version" \
    assert_false version_at_least 1.27.0 1.27.1

run_test "Numeric version comparison" \
    version_at_least 1.10.0 1.9.0

run_test "Missing patch component" \
    version_at_least 1.27 1.27.0

run_test "Missing path size" \
    assert_equal "-" "$(path_size "$TEST_ROOT/missing")"
