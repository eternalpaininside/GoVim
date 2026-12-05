#!/usr/bin/env bash

TEST_TOTAL=0
TEST_PASSED=0
TEST_FAILED=0

run_test() {
    local name="$1"
    shift

    TEST_TOTAL=$((TEST_TOTAL + 1))

    if "$@"; then
        TEST_PASSED=$((TEST_PASSED + 1))

        printf '\033[32m[PASS]\033[0m %s\n' "$name"
    else
        TEST_FAILED=$((TEST_FAILED + 1))

        printf '\033[31m[FAIL]\033[0m %s\n' "$name"
    fi
}

assert_equal() {
    local expected="$1"
    local actual="$2"

    if [[ "$expected" != "$actual" ]]; then
        printf '  Expected: %s\n' "$expected"
        printf '  Actual:   %s\n' "$actual"
        return 1
    fi
}

assert_false() {
    if "$@"; then
        printf '  Expected command to fail\n'
        return 1
    fi

    return 0
}

test_summary() {
    printf '\n'
    printf 'Total:  %s\n' "$TEST_TOTAL"
    printf 'Passed: %s\n' "$TEST_PASSED"
    printf 'Failed: %s\n' "$TEST_FAILED"

    [[ "$TEST_FAILED" -eq 0 ]]
}
