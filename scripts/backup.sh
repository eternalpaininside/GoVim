#!/usr/bin/env bash

UPDATE_BACKUP_DIR=""

backup_resource() {
    local name="$1"
    local source="$2"
    local destination="$3"
    local started="$SECONDS"

    if [[ -L "$source" || ! -d "$source" ]]; then
        die "Invalid backup source: $source"
    fi

    if ! cp -pR "$source" "$destination"; then
        progress_row "$name" "Failed"
        die "Failed to back up $name"
    fi

    progress_complete \
        "$name" \
        "Backed up" \
        "$(progress_size "$destination")" \
        "$(progress_duration "$((SECONDS - started))")"
}

create_update_backup() {
    local backup_root="$STATE_DIR/backups"

    mkdir -p "$backup_root" ||
        die "Failed to create backup directory"

    UPDATE_BACKUP_DIR="$(
        mktemp -d "$backup_root/update.XXXXXX"
    )" || die "Failed to initialize backup"

    printf 'in_progress\n' \
        > "$UPDATE_BACKUP_DIR/backup.status"

    progress_section "Update backup" 3

    backup_resource \
        "Configuration" \
        "$CONFIG_DIR" \
        "$UPDATE_BACKUP_DIR/configuration"

    backup_resource \
        "Plugins" \
        "$DATA_DIR/site/pack" \
        "$UPDATE_BACKUP_DIR/plugins"

    backup_resource \
        "Parsers" \
        "$DATA_DIR/site/parser" \
        "$UPDATE_BACKUP_DIR/parsers"

    printf 'completed\n' \
        > "$UPDATE_BACKUP_DIR/backup.status.tmp"

    mv -f \
        "$UPDATE_BACKUP_DIR/backup.status.tmp" \
        "$UPDATE_BACKUP_DIR/backup.status"

    progress_summary "Backup created"

    printf '\n  Backup: %s\n\n' "$UPDATE_BACKUP_DIR"
}

prune_update_backups() {
    local backup_root="$STATE_DIR/backups"
    local backup
    local status
    local newest=""
    local second_newest=""
    local removed=0
    local failed=0

    [[ -d "$backup_root" && ! -L "$backup_root" ]] ||
        return 1

    [[ -n "$UPDATE_BACKUP_DIR" ]] ||
        return 1

    local -a backups=()

    for backup in "$backup_root"/update.*; do
        [[ -d "$backup" && ! -L "$backup" ]] ||
            continue

        [[ -f "$backup/backup.status" ]] ||
            continue

        [[ ! -L "$backup/backup.status" ]] ||
            continue

        status="$(cat "$backup/backup.status")" ||
            continue

        [[ "$status" == "completed" ]] ||
            continue

        [[ "$backup" != "$UPDATE_BACKUP_DIR" ]] ||
            continue

        backups+=("$backup")

        if [[ -z "$newest" ]] ||
            [[ "$backup/backup.status" -nt "$newest/backup.status" ]]
        then
            second_newest="$newest"
            newest="$backup"

        elif [[ -z "$second_newest" ]] ||
            [[ "$backup/backup.status" -nt "$second_newest/backup.status" ]]
        then
            second_newest="$backup"
        fi
    done

    for backup in ${backups[@]+"${backups[@]}"}; do
        [[ "$backup" != "$newest" ]] ||
            continue

        [[ "$backup" != "$second_newest" ]] ||
            continue

        if rm -rf "$backup"; then
            removed=$((removed + 1))
        else
            log_warning "Failed to remove backup: $backup"
            failed=1
        fi
    done

    printf '  Old backups removed: %s\n' "$removed"

    return "$failed"
}
