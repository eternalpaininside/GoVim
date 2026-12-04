#!/usr/bin/env bash

print_installation_summary() {
    local elapsed

    elapsed="$(progress_duration \
        "$((SECONDS - INSTALL_STARTED))")"

    printf '\n'
    printf '\033[32m✓\033[0m \033[1mGoVim installed successfully\033[0m\n'
    printf '\n'

    printf '  %-18s %s\n' "Configuration:" "$CONFIG_DIR"
    printf '  %-18s %s\n' "Data:" "$DATA_DIR"
    printf '  %-18s %s\n' "State:" "$STATE_DIR"
    printf '  %-18s %s\n' "Cache:" "$CACHE_DIR"
    printf '  %-18s %s\n' "Launcher:" "$BIN_DIR/govim"
    printf '  %-18s %s\n' "Installation log:" "$INSTALL_LOG"

    printf '\n'

    printf '  %-18s \033[32m%s\033[0m\n' \
        "Healthcheck:" "Passed"

    printf '  %-18s \033[32m%s\033[0m\n' \
        "Total time:" "$elapsed"

    printf '\n'

    if (( PATH_CONFIGURED == 1 )); then
        if [[ -n "$PATH_CONFIG_FILE" ]]; then
            printf '  Restart your terminal or run:\n\n'

            printf '    \033[36msource %q\033[0m\n\n' \
                "$PATH_CONFIG_FILE"
        fi

        printf '  Start GoVim:\n\n'
        printf '    \033[36mgovim\033[0m\n'
    else
        printf '  Start GoVim using its full path:\n\n'

        printf '    \033[36m%q\033[0m\n' \
            "$BIN_DIR/govim"
    fi

    printf '\n'
}
