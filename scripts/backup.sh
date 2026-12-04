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
