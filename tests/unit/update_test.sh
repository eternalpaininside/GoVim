#!/usr/bin/env bash

source "$ROOT_DIR/scripts/common.sh"
source "$ROOT_DIR/scripts/install-state.sh"
source "$ROOT_DIR/scripts/progress.sh"
source "$ROOT_DIR/scripts/rollback.sh"
source "$ROOT_DIR/scripts/update.sh"

prepare_update_test() {
    local root

    root="$(mktemp -d "$TEST_ROOT/update.XXXXXX")" ||
        return 1

    ROOT_DIR="$root/source"
    CONFIG_HOME="$root/config"
    CONFIG_DIR="$CONFIG_HOME/govim"
    DATA_DIR="$root/data"
    STATE_DIR="$root/state"
    CACHE_DIR="$root/cache"
    BIN_DIR="$root/bin"

    CONFIG_FILES=(init.lua nvim-pack-lock.json)
    CONFIG_DIRECTORIES=(lua)

    mkdir -p \
        "$ROOT_DIR/lua" \
        "$CONFIG_DIR" \
        "$DATA_DIR/site/pack" \
        "$DATA_DIR/site/parser" \
        "$STATE_DIR" \
        "$CACHE_DIR" \
        "$BIN_DIR" || return 1

    printf 'old configuration\n' > "$CONFIG_DIR/init.lua"
    printf 'new configuration\n' > "$ROOT_DIR/init.lua"
    printf '{}\n' > "$ROOT_DIR/nvim-pack-lock.json"
    printf 'new module\n' > "$ROOT_DIR/lua/module.lua"

    printf 'history\n' > "$DATA_DIR/history.json"
    printf 'launcher\n' > "$BIN_DIR/govim"

    write_install_paths || return 1
    write_install_state completed || return 1

    progress_init
}

test_update_completed_state() (
    prepare_update_test || return 1
    verify_update_state
)

test_update_missing_installation() (
    prepare_update_test || return 1

    rm -f "$STATE_DIR/install.status"

    local output

    if output="$(verify_update_state 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"GoVim is not installed"* ]]
)

test_update_incomplete_installation() (
    prepare_update_test || return 1
    write_install_state in_progress || return 1

    local output

    if output="$(verify_update_state 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"Installation is incomplete"* ]]
)

test_update_uninstalled_state() (
    prepare_update_test || return 1
    write_install_state uninstalled || return 1

    local output

    if output="$(verify_update_state 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"GoVim is not installed"* ]]
)

test_update_valid_configuration() (
    prepare_update_test || return 1
    verify_update_configuration
)

test_update_missing_lockfile() (
    prepare_update_test || return 1

    rm -f "$ROOT_DIR/nvim-pack-lock.json"

    local output

    if output="$(verify_update_configuration 2>&1)"; then
        return 1
    fi

    [[ "$output" == *"Update plugin lockfile is missing"* ]]
)

test_replace_configuration() (
    prepare_update_test || return 1

    touch "$CONFIG_DIR/obsolete.lua"

    replace_update_configuration >/dev/null ||
        return 1

    cmp -s "$ROOT_DIR/init.lua" "$CONFIG_DIR/init.lua" &&
    cmp -s "$ROOT_DIR/nvim-pack-lock.json" \
        "$CONFIG_DIR/nvim-pack-lock.json" &&
    cmp -s "$ROOT_DIR/lua/module.lua" \
        "$CONFIG_DIR/lua/module.lua" &&
    [[ ! -e "$CONFIG_DIR/obsolete.lua" ]]
)

test_update_preserves_data() (
    prepare_update_test || return 1

    replace_update_configuration >/dev/null ||
        return 1

    assert_equal "history" \
        "$(cat "$DATA_DIR/history.json")" &&
    assert_equal "launcher" \
        "$(cat "$BIN_DIR/govim")" &&
    assert_equal "completed" \
        "$(cat "$STATE_DIR/install.status")"
)

test_update_plugins() (
    prepare_update_test || return 1

    touch "$DATA_DIR/site/pack/old-plugin"

    bootstrap_plugins() {
        mkdir -p "$DATA_DIR/site/pack" &&
        touch "$DATA_DIR/site/pack/new-plugin"
    }

    update_plugins || return 1

    [[ ! -e "$DATA_DIR/site/pack/old-plugin" ]] &&
    [[ -f "$DATA_DIR/site/pack/new-plugin" ]]
)

test_update_parsers() (
    prepare_update_test || return 1

    touch "$DATA_DIR/site/parser/old.so"

    bootstrap_parsers() {
        mkdir -p "$DATA_DIR/site/parser" &&
        touch "$DATA_DIR/site/parser/new.so"
    }

    update_parsers || return 1

    [[ ! -e "$DATA_DIR/site/parser/old.so" ]] &&
    [[ -f "$DATA_DIR/site/parser/new.so" ]]
)

test_update_plugin_symlink() (
    prepare_update_test || return 1

    local target="$DATA_DIR/protected"

    mkdir -p "$target" || return 1
    touch "$target/important"

    rmdir "$DATA_DIR/site/pack" || return 1
    ln -s "$target" "$DATA_DIR/site/pack" || return 1

    assert_false update_plugins &&
    [[ -L "$DATA_DIR/site/pack" ]] &&
    [[ -f "$target/important" ]]
)

test_update_parser_symlink() (
    prepare_update_test || return 1

    local target="$DATA_DIR/protected"

    mkdir -p "$target" || return 1
    touch "$target/important"

    rmdir "$DATA_DIR/site/parser" || return 1
    ln -s "$target" "$DATA_DIR/site/parser" || return 1

    assert_false update_parsers &&
    [[ -L "$DATA_DIR/site/parser" ]] &&
    [[ -f "$target/important" ]]
)

run_test "Allow update of completed installation" \
    test_update_completed_state

run_test "Reject update without installation" \
    test_update_missing_installation

run_test "Reject update of incomplete installation" \
    test_update_incomplete_installation

run_test "Reject update of uninstalled GoVim" \
    test_update_uninstalled_state

run_test "Validate update configuration" \
    test_update_valid_configuration

run_test "Reject missing update lockfile" \
    test_update_missing_lockfile

run_test "Replace configuration" \
    test_replace_configuration

run_test "Preserve data during configuration update" \
    test_update_preserves_data

run_test "Replace plugins" \
    test_update_plugins

run_test "Replace parsers" \
    test_update_parsers

run_test "Reject plugin directory symlink" \
    test_update_plugin_symlink

run_test "Reject parser directory symlink" \
    test_update_parser_symlink
