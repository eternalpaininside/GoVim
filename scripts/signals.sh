#!/usr/bin/env bash

ACTIVE_PID=""
ACTIVE_TASK=""
INSTALL_TEMP_PATH=""

initialize_signals() {
   trap installer_cleanup EXIT
    trap 'interrupt_installation 130' INT
    trap 'interrupt_installation 143' TERM
}

stop_active_process() {
    local pid="$ACTIVE_PID"
    local attempt

    [[ -n "$pid" ]] || return 0

    kill -TERM -- "-$pid" 2>/dev/null || true

    for attempt in 1 2 3 4 5 6 7 8 9 10; do
        if ! kill -0 -- "-$pid" 2>/dev/null; then
            break
        fi

        sleep 0.1
    done

    if kill -0 -- "-$pid" 2>/dev/null; then
        kill -KILL -- "-$pid" 2>/dev/null || true
    fi

    wait "$pid" 2>/dev/null || true

    ACTIVE_PID=""
    ACTIVE_TASK=""
}

installer_cleanup() {
    local status=$?

    trap - EXIT
    trap '' INT TERM

    stop_active_process

    if [[ -n "$INSTALL_TEMP_PATH" ]]; then
        rm -rf -- "$INSTALL_TEMP_PATH" ||
            log_warning "Unable to clean temporary files"

        INSTALL_TEMP_PATH=""
    fi

    release_install_lock

    exit "$status"
}

interrupt_installation() {
    local status="$1"

    trap '' INT TERM

    progress_clear

    printf '\n'

    if [[ -n "$ACTIVE_TASK" ]]; then
        progress_row "$ACTIVE_TASK" "Interrupted"
    fi

    log_warning "Installation interrupted"

    stop_active_process

    printf '\n'
    printf '  Total time: %s\n' \
        "$(progress_duration "$((SECONDS - INSTALL_STARTED))")"

    printf '  Installation can be resumed with ./install.sh\n'
    printf '\n'

    exit "$status"
}
