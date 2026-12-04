#!/usr/bin/env bash

PROGRESS_INTERVAL=0.15
PROGRESS_CURRENT=0
PROGRESS_TOTAL=0
PROGRESS_STARTED=0
PROGRESS_TTY=0

progress_init() {
    INSTALL_LOG="$STATE_DIR/install.log"

    mkdir -p "$STATE_DIR"
    : > "$INSTALL_LOG"

    if [[ -t 1 && "${TERM:-dumb}" != "dumb" ]]; then
        PROGRESS_TTY=1
    fi
}

progress_section() {
    local title="$1"

    PROGRESS_CURRENT=0
    PROGRESS_TOTAL="${2:-0}"
    PROGRESS_STARTED="$SECONDS"

    printf '\n\033[1;34m==>\033[0m \033[1m%s\033[0m\n\n' \
        "$title"
}

progress_duration() {
    local seconds="$1"

    printf '%02d:%02d' \
        "$((seconds / 60))" \
        "$((seconds % 60))"
}

progress_clear() {
    if (( PROGRESS_TTY == 1 )); then
        printf '\r\033[2K'
    fi
}

progress_size() {
    local path="$1"
    local size

    if [[ ! -e "$path" ]]; then
        printf '%s\n' "-"
        return 0
    fi

    size="$(du -sh "$path" 2>/dev/null | awk '{print $1}')" ||
        size="-"

    printf '%s\n' "${size:--}"
}

progress_row() {
    local name="$1"
    local status="$2"
    local size="${3:--}"
    local elapsed="${4:--}"

    local color
    local symbol

    case "$status" in
        Installed|Copied|Verified|Removed|"Backed up"|Restored|Updated)
            color=32
            symbol="✓"
            ;;
        "Already installed"|Skipped)
            color=90
            symbol="✓"
            ;;
        Failed)
            color=31
            symbol="✗"
            ;;
		Interrupted)
			color=33
			symbol="!"
			;;
        *)
            color=36
            symbol="•"
            ;;
    esac

    progress_clear

    printf '  \033[%sm%s\033[0m %-30s ' \
        "$color" "$symbol" "$name"

    printf '\033[%sm%-18s\033[0m %9s  %7s  %s\n' \
        "$color" \
        "$status" \
        "$size" \
        "$PROGRESS_CURRENT/$PROGRESS_TOTAL" \
        "$elapsed"
}

progress_complete() {
    local name="$1"
    local status="$2"
    local size="${3:--}"
    local elapsed="${4:--}"

    PROGRESS_CURRENT=$((PROGRESS_CURRENT + 1))

    progress_row "$name" "$status" "$size" "$elapsed"
}

progress_skip() {
    progress_complete "$1" "Already installed"
}

progress_installed() {
    progress_complete "$1" "Installed" "${2:--}" "${3:--}"
}

progress_pending() {
    local name="$1"
    local started="$2"
    local frame="$3"
    local status="${4:-Installing}"

    local frames=(
        "⠋" "⠙" "⠹" "⠸" "⠼"
        "⠴" "⠦" "⠧" "⠇" "⠏"
    )

    local spinner="${frames[$((frame % ${#frames[@]}))]}"
    local elapsed

    elapsed="$(progress_duration "$((SECONDS - started))")"

    progress_clear

    printf '  \033[35m%s\033[0m %-30s ' \
        "$spinner" "$name"

    printf '\033[36m%-18s\033[0m %9s  %7s  %s' \
        "$status" \
        "-" \
        "$PROGRESS_CURRENT/$PROGRESS_TOTAL" \
        "$elapsed"
}

progress_run() {
    local name="$1"
    local size_path="$2"
    shift 2

    local started="$SECONDS"
    local status=0
    local frame=0
    local pid
    local elapsed

    printf '\n==> %s\n' "$name" >> "$INSTALL_LOG"

	ACTIVE_TASK="$name"

	set -m

    "$@" >> "$INSTALL_LOG" 2>&1 &
    pid=$!

	ACTIVE_PID="$pid"
	set +m

    if (( PROGRESS_TTY == 1 )); then
        while kill -0 "$pid" 2>/dev/null; do
            progress_pending "$name" "$started" "$frame"

            frame=$((frame + 1))

            sleep "$PROGRESS_INTERVAL"
        done
    else
        printf '  Installing %s (%s/%s)...\n' \
            "$name" "$PROGRESS_CURRENT" "$PROGRESS_TOTAL"
    fi

    wait "$pid" || status=$?

	ACTIVE_PID=""
	ACTIVE_TASK=""

    elapsed="$(progress_duration "$((SECONDS - started))")"

    if (( status == 0 )); then
        progress_installed \
            "$name" \
            "$(progress_size "$size_path")" \
            "$elapsed"
    else
        progress_row "$name" "Failed" "-" "$elapsed"

        printf '  Exit code: %d\n' "$status"
        printf '  Log: %s\n' "$INSTALL_LOG"
    fi

    return "$status"
}

progress_summary() {
    local title="$1"
    local elapsed

    elapsed="$(progress_duration "$((SECONDS - PROGRESS_STARTED))")"

    printf '\n'

    if (( PROGRESS_CURRENT != PROGRESS_TOTAL )); then
        progress_row "$title" "Failed" "-" "$elapsed"
        return 1
    fi

    printf '  \033[32m✓\033[0m %-30s %28s  %7s  %s\n' \
        "$title" \
        "" \
        "$PROGRESS_CURRENT/$PROGRESS_TOTAL" \
        "$elapsed"
}

progress_plugins_read() {
    tr '\r' '\n' < "$INSTALL_LOG" |
        awk '
            /vim.pack:.*Installing plugins.* - / {
                name = $0
                sub(/^.*Installing plugins \([0-9]+\/[0-9]+\) - /, "", name)

                if (!seen[name]++) {
                    print name
                }
            }
        '
}

progress_run_plugins() {
    local plugins="$1"
    shift

    local pid
    local status=0
    local frame=0
    local started="$SECONDS"
    local name
    local completed
    local displayed=""

    while IFS= read -r name; do
        [[ -z "$name" ]] && continue

        if plugin_is_installed "$name"; then
            progress_complete \
                "$name" \
                "Already installed" \
                "$(progress_size "$DATA_DIR/site/pack/core/opt/$name")"

            displayed="${displayed}"$'\n'"${name}"
        fi
    done <<< "$plugins"

	ACTIVE_TASK="Neovim plugins"

	set -m

    "$@" >> "$INSTALL_LOG" 2>&1 &
    pid=$!

	ACTIVE_PID="$pid"
	set +m

    while true; do
        completed="$(progress_plugins_read)"

        while IFS= read -r name; do
            [[ -z "$name" ]] && continue

            if ! grep -Fxq -- "$name" <<< "$plugins"; then
                continue
            fi

            if grep -Fxq -- "$name" <<< "$displayed"; then
                continue
            fi

            if ! plugin_is_installed "$name"; then
                continue
            fi

            progress_installed \
                "$name" \
                "$(progress_size "$DATA_DIR/site/pack/core/opt/$name")"

            displayed="${displayed}"$'\n'"${name}"

        done <<< "$completed"

        if ! kill -0 "$pid" 2>/dev/null; then
            break
        fi

        if (( PROGRESS_TTY == 1 )); then
            if (( PROGRESS_CURRENT < PROGRESS_TOTAL )); then
                progress_pending \
                    "Neovim plugins" \
                    "$started" \
                    "$frame" \
                    "Installing"
            else
                progress_pending \
                    "Neovim plugins" \
                    "$started" \
                    "$frame" \
                    "Finalizing"
            fi
        fi

        frame=$((frame + 1))

        sleep "$PROGRESS_INTERVAL"
    done

    wait "$pid" || status=$?

	ACTIVE_PID=""
	ACTIVE_TASK=""

    progress_clear

    if (( status != 0 )); then
        progress_row "Neovim plugins" "Failed"

        printf '  Exit code: %d\n' "$status"
        printf '  Log: %s\n' "$INSTALL_LOG"

        return "$status"
    fi

    while IFS= read -r name; do
        [[ -z "$name" ]] && continue

        if ! plugin_is_installed "$name"; then
            progress_row "$name" "Failed"

            printf '  Plugin is missing or incomplete: %s\n' "$name"
            printf '  Log: %s\n' "$INSTALL_LOG"

            return 1
        fi

        if grep -Fxq -- "$name" <<< "$displayed"; then
            continue
        fi

        progress_installed \
            "$name" \
            "$(progress_size "$DATA_DIR/site/pack/core/opt/$name")"

        displayed="${displayed}"$'\n'"${name}"

    done <<< "$plugins"

    progress_summary "Plugins installed"
}
