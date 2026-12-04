#!/usr/bin/env bash

PROGRESS_WIDTH=30
PROGRESS_INTERVAL=0.15

progress_init() {
    INSTALL_LOG="$STATE_DIR/install.log"

    mkdir -p "$STATE_DIR"
    : > "$INSTALL_LOG"

    PROGRESS_TTY=0

    if [[ -t 1 && "${TERM:-dumb}" != "dumb" ]]; then
        PROGRESS_TTY=1
    fi
}

progress_section() {
    printf '\n\033[1;34m==>\033[0m \033[1m%s\033[0m\n\n' "$1"
}

progress_duration() {
    local seconds="$1"

    printf '%02d:%02d' \
        "$((seconds / 60))" \
        "$((seconds % 60))"
}

progress_bar() {
    local current="$1"
    local total="$2"
    local label="$3"

    if (( total <= 0 )); then
        return 0
    fi

    local percent=$((current * 100 / total))

    if (( percent > 100 )); then
        percent=100
    fi

    local filled=$((percent * PROGRESS_WIDTH / 100))
    local bar=""
    local i

    for ((i = 0; i < PROGRESS_WIDTH; i++)); do
        if (( i < filled )); then
            bar="${bar}━"
        else
            bar="${bar}─"
        fi
    done

    if (( PROGRESS_TTY == 1 )); then
        printf '\r\033[2K'
    fi

    printf '  %-22s \033[36m%s\033[0m %3d%% (%d/%d)' \
        "$label" "$bar" "$percent" "$current" "$total"

    if (( current >= total || PROGRESS_TTY == 0 )); then
        printf '\n'
    fi
}

progress_animate() {
    local pid="$1"
    local label="$2"
    local started="$3"

    local position=0
    local direction=1
    local segment=5
    local bar
    local elapsed
    local i

    while kill -0 "$pid" 2>/dev/null; do
        bar=""

        for ((i = 0; i < PROGRESS_WIDTH; i++)); do
            if (( i >= position && i < position + segment )); then
                bar="${bar}━"
            else
                bar="${bar}─"
            fi
        done

        elapsed=$(progress_duration "$((SECONDS - started))")

        printf '\r\033[2K  %-22s \033[36m%s\033[0m %s' \
            "$label" "$bar" "$elapsed"

        position=$((position + direction))

        if (( position >= PROGRESS_WIDTH - segment )); then
            direction=-1
        elif (( position <= 0 )); then
            direction=1
        fi

        sleep "$PROGRESS_INTERVAL"
    done
}

progress_run() {
    local label="$1"
    shift

    local started="$SECONDS"
    local status=0
    local pid
    local elapsed

    printf '\n==> %s\n' "$label" >> "$INSTALL_LOG"

    if (( PROGRESS_TTY == 0 )); then
        printf '  Installing %s...\n' "$label"
    fi

    "$@" >> "$INSTALL_LOG" 2>&1 &
    pid=$!

    if (( PROGRESS_TTY == 1 )); then
        progress_animate "$pid" "$label" "$started"
    fi

    wait "$pid" || status=$?

    elapsed=$(progress_duration "$((SECONDS - started))")

    if (( PROGRESS_TTY == 1 )); then
        printf '\r\033[2K'
    fi

    if (( status == 0 )); then
        printf '  \033[32m✓\033[0m %-22s Completed  %s\n' \
            "$label" "$elapsed"
    else
        printf '  \033[31m✗\033[0m %-22s Failed     %s\n' \
            "$label" "$elapsed"

        printf '  Exit code: %d\n' "$status"
        printf '  Log: %s\n' "$INSTALL_LOG"
    fi

    return "$status"
}

progress_skip() {
    printf '  \033[32m✓\033[0m %-22s \033[90mAlready installed\033[0m\n' \
        "$1"
}
