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

progress_plugin_size() {
    local name="$1"
    local path="$DATA_DIR/site/pack/core/opt/$name"

    if [[ -d "$path" ]]; then
        du -sh "$path" 2>/dev/null | awk '{print $1}'
    else
        printf '%s\n' "-"
    fi
}

progress_installed() {
    local name="$1"
    local size="${2:-}"

    printf '  \033[32m✓\033[0m %-30s \033[32m%-14s\033[0m %9s\n' \
        "$name" "Installed" "$size"
}

progress_pending() {
    local label="$1"
    local current="$2"
    local total="$3"
    local started="$4"
    local frame="$5"

    local frames=("⠋" "⠙" "⠹" "⠸" "⠼" "⠴" "⠦" "⠧" "⠇" "⠏")
    local spinner="${frames[$((frame % ${#frames[@]}))]}"
    local elapsed

    elapsed="$(progress_duration "$((SECONDS - started))")"

    printf '\r\033[2K'
    printf '  \033[35m%s\033[0m %-30s %3d/%d  %s' \
        "$spinner" "$label" "$current" "$total" "$elapsed"
}

progress_summary() {
    local label="$1"
    local current="$2"
    local total="$3"
    local started="$4"

    local elapsed
    elapsed="$(progress_duration "$((SECONDS - started))")"

    printf '\n'
    printf '  \033[32m✓\033[0m %-30s %3d/%d  %s\n' \
        "$label" "$current" "$total" "$elapsed"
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

progress_next_plugin() {
    local plugins="$1"
    local completed="$2"

    printf '%s\n' "$plugins" |
        awk -v completed="$completed" '
            BEGIN {
                n = split(completed, names, "\n")

                for (i = 1; i <= n; i++) {
                    installed[names[i]] = 1
                }
            }

            NF && !installed[$0] {
                print
                exit
            }
        '
}

progress_run_plugins() {
    local total="$1"
	local plugins="$2"
    shift 2

    local pid
    local status=0
    local current=0
    local displayed=0
    local frame=0
    local started="$SECONDS"
    local name
	local pending

    "$@" >> "$INSTALL_LOG" 2>&1 &
    pid=$!

    while true; do
        current=0

        while IFS= read -r name; do
            [[ -z "$name" ]] && continue

            current=$((current + 1))

            if (( current > displayed )); then
                if (( PROGRESS_TTY == 1 )); then
                    printf '\r\033[2K'
                fi

				progress_installed "$name" "$(progress_plugins_size "$name")"
            fi
        done < <(progress_plugins_read)

        displayed="$current"

        if ! kill -0 "$pid" 2>/dev/null; then
            break
        fi

        if (( PROGRESS_TTY == 1 )); then
            if (( current < total )); then
				pending="$(progress_next_plugin \
					"$plugins" \
					"$(progress_plugins_read)")"

				progress_pending \
					"${pending:-Pending plugins}" \
					"$current" \
					"$total" \
					"$started" \
					"$frame"
			else
                progress_pending \
                    "Finalizing Neovim" \
                    "$current" \
                    "$total" \
                    "$started" \
                    "$frame"
            fi
        fi

        frame=$((frame + 1))

        sleep "$PROGRESS_INTERVAL"
    done

    wait "$pid" || status=$?

    if (( PROGRESS_TTY == 1 )); then
        printf '\r\033[2K'
    fi

    if (( status != 0 )); then
        printf '  \033[31m✗\033[0m Plugin installation failed\n'
        printf '  Exit code: %d\n' "$status"
        printf '  Log: %s\n' "$INSTALL_LOG"

        return "$status"
    fi

    if (( current != total )); then
        printf '  \033[31m✗\033[0m Unexpected plugin count: %d/%d\n' \
            "$current" "$total"

        return 1
    fi

    progress_summary \
        "Plugins installed" \
        "$current" \
        "$total" \
        "$started"
}
