#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

TEST_ROOT="$(mktemp -d)"

trap 'rm -rf -- "${TEST_ROOT:?}"' EXIT

source "$ROOT_DIR/tests/helpers.sh"

printf '\nGoVim Test Suite\n\n'

for file in "$ROOT_DIR"/tests/unit/*_test.sh; do
    printf '\n--- %s ---\n\n' "$(basename "$file")"

    source "$file"
done

test_summary
