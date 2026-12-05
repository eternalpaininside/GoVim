#!/usr/bin/env bash

source "$ROOT_DIR/scripts/common.sh"
source "$ROOT_DIR/scripts/progress.sh"
source "$ROOT_DIR/scripts/backup.sh"
source "$ROOT_DIR/scripts/rollback.sh"

prepare_backup_test() {
    local root

    root="$(mktemp -d "$TEST_ROOT/backup.XXXXXX")" ||
        return 1

    CONFIG_DIR="$root/config"
    DATA_DIR="$root/data"
    STATE_DIR="$root/state"

    UPDATE_BACKUP_DIR=""

    mkdir -p \
        "$CONFIG_DIR" \
        "$DATA_DIR/site/pack" \
        "$DATA_DIR/site/parser" \
        "$STATE_DIR" || return 1

    printf 'original configuration\n' \
        > "$CONFIG_DIR/init.lua"

    printf 'original plugin\n' \
        > "$DATA_DIR/site/pack/plugin.lua"

    printf 'original parser\n' \
        > "$DATA_DIR/site/parser/go.so"

    printf 'user history\n' \
        > "$DATA_DIR/history.json"

    progress_init
}

test_create_backup() (
    prepare_backup_test || return 1
    create_update_backup >/dev/null || return 1

    validate_update_backup "$UPDATE_BACKUP_DIR" &&
    assert_equal "completed" \
        "$(cat "$UPDATE_BACKUP_DIR/backup.status")"
)

test_backup_contents() (
    prepare_backup_test || return 1
    create_update_backup >/dev/null || return 1

    cmp -s \
        "$CONFIG_DIR/init.lua" \
        "$UPDATE_BACKUP_DIR/configuration/init.lua" &&

    cmp -s \
        "$DATA_DIR/site/pack/plugin.lua" \
        "$UPDATE_BACKUP_DIR/plugins/plugin.lua" &&

    cmp -s \
        "$DATA_DIR/site/parser/go.so" \
        "$UPDATE_BACKUP_DIR/parsers/go.so"
)

test_backup_independence() (
    prepare_backup_test || return 1
    create_update_backup >/dev/null || return 1

    printf 'modified configuration\n' \
        > "$CONFIG_DIR/init.lua"

    assert_equal "original configuration" \
        "$(cat "$UPDATE_BACKUP_DIR/configuration/init.lua")"
)

test_rollback() (
    prepare_backup_test || return 1
    create_update_backup >/dev/null || return 1

    printf 'new configuration\n' > "$CONFIG_DIR/init.lua"
    printf 'new plugin\n' > "$DATA_DIR/site/pack/plugin.lua"
    printf 'new parser\n' > "$DATA_DIR/site/parser/go.so"

    touch "$CONFIG_DIR/new.lua"

    rollback_update "$UPDATE_BACKUP_DIR" >/dev/null ||
        return 1

    assert_equal "original configuration" \
        "$(cat "$CONFIG_DIR/init.lua")" &&

    assert_equal "original plugin" \
        "$(cat "$DATA_DIR/site/pack/plugin.lua")" &&

    assert_equal "original parser" \
        "$(cat "$DATA_DIR/site/parser/go.so")" &&

    [[ ! -e "$CONFIG_DIR/new.lua" ]]
)

test_rollback_preserves_data() (
    prepare_backup_test || return 1
    create_update_backup >/dev/null || return 1

    printf 'updated history\n' > "$DATA_DIR/history.json"

    rollback_update "$UPDATE_BACKUP_DIR" >/dev/null ||
        return 1

    assert_equal "updated history" \
        "$(cat "$DATA_DIR/history.json")"
)

test_incomplete_backup() (
    prepare_backup_test || return 1
    create_update_backup >/dev/null || return 1

    printf 'in_progress\n' \
        > "$UPDATE_BACKUP_DIR/backup.status"

    assert_false validate_update_backup "$UPDATE_BACKUP_DIR"
)

test_missing_backup_resource() (
    prepare_backup_test || return 1
    create_update_backup >/dev/null || return 1

    rm -rf "$UPDATE_BACKUP_DIR/plugins"

    assert_false validate_update_backup "$UPDATE_BACKUP_DIR"
)

test_invalid_rollback_preserves_configuration() (
    prepare_backup_test || return 1
    create_update_backup >/dev/null || return 1

    rm -rf "$UPDATE_BACKUP_DIR/parsers"

    assert_false rollback_update "$UPDATE_BACKUP_DIR" \
        >/dev/null 2>&1 || return 1

    assert_equal "original configuration" \
        "$(cat "$CONFIG_DIR/init.lua")"
)

test_backup_pruning() (
    prepare_backup_test || return 1

    local backup_root="$STATE_DIR/backups"
    local name

    mkdir -p "$backup_root" || return 1

    for name in old middle recent current incomplete; do
        mkdir -p "$backup_root/update.$name" ||
            return 1

        printf 'completed\n' \
            > "$backup_root/update.$name/backup.status"
    done

    printf 'in_progress\n' \
        > "$backup_root/update.incomplete/backup.status"

    touch -t 202601010000 \
        "$backup_root/update.old/backup.status" || return 1

    touch -t 202601020000 \
        "$backup_root/update.middle/backup.status" || return 1

    touch -t 202601030000 \
        "$backup_root/update.recent/backup.status" || return 1

    UPDATE_BACKUP_DIR="$backup_root/update.current"

    prune_update_backups >/dev/null || return 1

    [[ ! -e "$backup_root/update.old" ]] &&
    [[ -d "$backup_root/update.middle" ]] &&
    [[ -d "$backup_root/update.recent" ]] &&
    [[ -d "$backup_root/update.current" ]] &&
    [[ -d "$backup_root/update.incomplete" ]]
)

test_prune_first_backup() (
    prepare_backup_test || return 1
    create_update_backup >/dev/null || return 1

    prune_update_backups >/dev/null || return 1

    [[ -d "$UPDATE_BACKUP_DIR" ]] &&
    [[ -f "$UPDATE_BACKUP_DIR/backup.status" ]]
)


run_test "Create update backup" \
    test_create_backup

run_test "Verify backup contents" \
    test_backup_contents

run_test "Backup independence" \
    test_backup_independence

run_test "Restore previous version" \
    test_rollback

run_test "Preserve user data during rollback" \
    test_rollback_preserves_data

run_test "Reject incomplete backup" \
    test_incomplete_backup

run_test "Reject missing backup resource" \
    test_missing_backup_resource

run_test "Preserve configuration on invalid rollback" \
    test_invalid_rollback_preserves_configuration

run_test "Prune old completed backups" \
    test_backup_pruning

run_test "Prune backups after first update" \
    test_prune_first_backup
