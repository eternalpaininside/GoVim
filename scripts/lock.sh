#!/usr/bin/env bash

INSTALL_LOCK=""
INSTALL_LOCK_ACQUIRED=0

acquire_install_lock() {
	INSTALL_LOCK="${STATE_DIR}.lock"

	mkdir -p "$(dirname "$STATE_DIR")"

	if ! mkdir "$INSTALL_LOCK" 2>/dev/null; then
		local pid=""

		if [[ -f "$INSTALL_LOCK/pid" ]]; then
			pid="$(cat "$INSTALL_LOCK/pid")"
		fi

		if [[ "$pid" =~ ^[1-9][0-9]*$ ]]; then
			if kill -0 "$pid" 2>/dev/null ||
				ps -p "$pid" >/dev/null 2>&1; then
			die "Installation is locked (PID: $pid)"
			fi

			log_warning "Possible stale installation lock (PID: $pid)"
		else
			log_warning "Installation lock has no valid PID"
		fi

		printf '  Lock: %s\n' "$INSTALL_LOCK"
		printf '  Verify that no installation processes are running.\n'
		printf '  Remove the lock manually and restart installation.\n'

		die "Unable to acquire installation lock"
	fi    

	INSTALL_LOCK_ACQUIRED=1

	printf '%s\n' "$$" > "$INSTALL_LOCK/pid"
}

release_install_lock() {
	if (( INSTALL_LOCK_ACQUIRED == 1 )); then
		rm -f "$INSTALL_LOCK/pid" || return 1
		rmdir "$INSTALL_LOCK" || return 1
		INSTALL_LOCK_ACQUIRED=0
	fi
}
