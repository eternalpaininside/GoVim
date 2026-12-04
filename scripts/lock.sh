#!/usr/bin/env bash

INSTALL_LOCK=""
INSTALL_LOCK_ACQUIRED=0

acquire_install_lock() {
    INSTALL_LOCK="$STATE_DIR/install.lock"

    mkdir -p "$STATE_DIR"

    if ! mkdir "$INSTALL_LOCK" 2>/dev/null; then
        local pid="unknown"

        if [[ -f "$INSTALL_LOCK/pid" ]]; then
            pid="$(cat "$INSTALL_LOCK/pid")"
        fi

        die "Installation is locked (PID: $pid). Lock: $INSTALL_LOCK"
    fi

    INSTALL_LOCK_ACQUIRED=1

    trap release_install_lock EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM

    printf '%s\n' "$$" > "$INSTALL_LOCK/pid"
}

release_install_lock() {
    if (( INSTALL_LOCK_ACQUIRED == 1 )); then
        rm -f "$INSTALL_LOCK/pid"
        rmdir "$INSTALL_LOCK"
        INSTALL_LOCK_ACQUIRED=0
    fi
}
