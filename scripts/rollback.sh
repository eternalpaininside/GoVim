#!/usr/bin/env bash

validate_update_backup() {
    local backup="$1"
    local resource

    [[ -d "$backup" && ! -L "$backup" ]] ||
        return 1

    [[ -f "$backup/backup.status" ]] ||
        return 1

    [[ "$(cat "$backup/backup.status")" == "completed" ]] ||
        return 1

    for resource in configuration plugins parsers; do
        [[ -d "$backup/$resource" &&
           ! -L "$backup/$resource" ]] ||
            return 1
    done
}

restore_resource() {
    local name="$1"
    local source="$2"
    local destination="$3"
	local status="${4:-Restored}"
    local started="$SECONDS"
    local staging
    local previous

    if [[ -L "$destination" ]]; then
        return 1
    fi

    if [[ -e "$destination" && ! -d "$destination" ]]; then
        return 1
    fi

    mkdir -p "$(dirname "$destination")" ||
        return 1

    staging="$(mktemp -d "${destination}.restore.XXXXXX")" ||
        return 1

    if ! cp -pR "$source/." "$staging/"; then
        rm -rf "$staging"
        return 1
    fi

    previous="${staging}.previous"

    if [[ -e "$destination" ]]; then
        if ! mv "$destination" "$previous"; then
            rm -rf "$staging"
            return 1
        fi
    fi

    if ! mv "$staging" "$destination"; then
        if [[ -d "$previous" ]]; then
            mv "$previous" "$destination" ||
                log_error "Previous resource: $previous"
        fi

        return 1
    fi

    if [[ -d "$previous" ]]; then
        rm -rf "$previous" || return 1
    fi

    progress_complete \
        "$name" \
        "$status" \
        "$(progress_size "$destination")" \
        "$(progress_duration "$((SECONDS - started))")"
}

rollback_update() {
    local backup="$1"

    validate_update_backup "$backup" || {
        log_error "Invalid or incomplete backup"
        return 1
    }

    progress_section "Update rollback" 3

    restore_resource \
        "Configuration" \
        "$backup/configuration" \
        "$CONFIG_DIR" || return 1

    restore_resource \
        "Plugins" \
        "$backup/plugins" \
        "$DATA_DIR/site/pack" || return 1

    restore_resource \
        "Parsers" \
        "$backup/parsers" \
        "$DATA_DIR/site/parser" || return 1

    progress_summary "Rollback completed"
}
