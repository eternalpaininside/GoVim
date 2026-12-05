#!/usr/bin/env bash

source "$ROOT_DIR/scripts/common.sh"
source "$ROOT_DIR/scripts/versions.sh"
source "$ROOT_DIR/scripts/dependencies.sh"

prepare_dependencies_test() {
    progress_section() { :; }
    progress_summary() { :; }
    progress_skip() { :; }

    ensure_homebrew() { :; }

    brew() {
        printf '/mock/Cellar\n'
    }
}

test_dependencies_available() (
    prepare_dependencies_test

    has_command() { return 0; }
    progress_run() { return 1; }

    ensure_system_dependencies macos
)

test_missing_linux_dependencies() (
    prepare_dependencies_test

    has_command() {
        [[ "$1" != "nvim" ]]
    }

    local output

    if output="$(ensure_system_dependencies linux 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"Install missing dependencies"* ]] &&
    [[ "$output" == *"- nvim"* ]]
)

test_dependency_installation_cancelled() (
    prepare_dependencies_test

    has_command() {
        [[ "$1" != "nvim" ]]
    }

    local output

    if output="$(
        ensure_system_dependencies macos <<< "n" 2>&1
    )"; then
        return 1
    fi

    [[ "$output" == *"Installation cancelled"* ]]
)

test_dependency_installation() (
    prepare_dependencies_test

    local installed=0

    has_command() {
        [[ "$1" != "nvim" || "$installed" -eq 1 ]]
    }

    progress_run() {
        [[ "$1" == "nvim" ]] &&
        [[ "$2" == "/mock/Cellar/neovim" ]] &&
        [[ "$3" == "brew" ]] &&
        [[ "$4" == "install" ]] &&
        [[ "$5" == "neovim" ]] || return 1

        installed=1
    }

    ensure_system_dependencies macos <<< "y" ||
        return 1

    [[ "$installed" -eq 1 ]]
)

test_dependency_installation_failure() (
    prepare_dependencies_test

    has_command() {
        [[ "$1" != "nvim" ]]
    }

    progress_run() {
        return 1
    }

    local output

    if output="$(
        ensure_system_dependencies macos <<< "y" 2>&1
    )"; then
        return 1
    fi

    [[ "$output" == *"Failed to install neovim"* ]]
)

test_dependency_unavailable_after_install() (
    prepare_dependencies_test

    has_command() {
        [[ "$1" != "nvim" ]]
    }

    progress_run() {
        return 0
    }

    local output

    if output="$(
        ensure_system_dependencies macos <<< "y" 2>&1
    )"; then
        return 1
    fi

    [[ "$output" == *"nvim is not available after installation"* ]]
)

test_missing_compiler() (
    prepare_dependencies_test

    has_command() {
        [[ "$1" != "cc" ]]
    }

    local output

    if output="$(
        ensure_system_dependencies macos <<< "y" 2>&1
    )"; then
        return 1
    fi

    [[ "$output" == *"xcode-select --install"* ]]
)

run_test "Resolve Neovim package" \
    assert_equal "neovim" "$(brew_package nvim)"

run_test "Resolve Ripgrep package" \
    assert_equal "ripgrep" "$(brew_package rg)"

run_test "Resolve unchanged package" \
    assert_equal "git" "$(brew_package git)"

run_test "All dependencies available" \
    test_dependencies_available

run_test "Report missing Linux dependencies" \
    test_missing_linux_dependencies

run_test "Cancel dependency installation" \
    test_dependency_installation_cancelled

run_test "Install missing dependency" \
    test_dependency_installation

run_test "Handle dependency installation failure" \
    test_dependency_installation_failure

run_test "Verify dependency after installation" \
    test_dependency_unavailable_after_install

run_test "Reject missing compiler" \
    test_missing_compiler
