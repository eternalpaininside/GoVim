#!/usr/bin/env bash

healthcheck_system() {
    local dependency

    for dependency in "${SYSTEM_DEPENDENCIES[@]}"; do
        has_command "$dependency" || return 1
    done
}

healthcheck_versions() {
    local nvim_version
    local go_version

    nvim_version="$(extract_version "$(nvim --version)")"
    go_version="$(extract_version "$(go version)")"

    [[ -n "$nvim_version" && -n "$go_version" ]] || return 1

    version_at_least "$nvim_version" "$MIN_NVIM_VERSION" &&
        version_at_least "$go_version" "$MIN_GO_VERSION"
}

healthcheck_go_tools() {
    local entry
    local name

    for entry in "${GO_TOOLS[@]}"; do
        name="${entry%%|*}"

        has_command "$name" || return 1
    done
}

healthcheck_configuration() {
    local file
    local directory

    for file in "${CONFIG_FILES[@]}"; do
        [[ -s "$CONFIG_DIR/$file" ]] || return 1
    done

    for directory in "${CONFIG_DIRECTORIES[@]}"; do
        [[ -d "$CONFIG_DIR/$directory" ]] || return 1
    done
}

healthcheck_plugins() {
    env NVIM_APPNAME="$APP_NAME" \
        GOVIM_LOCK_FILE="$CONFIG_DIR/nvim-pack-lock.json" \
        nvim --headless -u NONE -i NONE \
        -c 'lua
            local ok, err = pcall(function()
                local file = assert(io.open(
                    vim.env.GOVIM_LOCK_FILE, "r"
                ))

                local lock = vim.json.decode(file:read("*a"))
                file:close()

                for name in pairs(lock.plugins) do
                    local path = vim.fn.stdpath("data")
                        .. "/site/pack/core/opt/"
                        .. name

                    assert(
                        vim.fn.isdirectory(path) == 1,
                        "Missing plugin: " .. name
                    )
                end
            end)

            if not ok then
                io.stderr:write(tostring(err) .. "\n")
                vim.cmd("cquit")
            end
        ' \
        -c 'qa!'
}

healthcheck_parsers() {
    env NVIM_APPNAME="$APP_NAME" \
        nvim --headless -u NONE -i NONE \
        -c 'lua
            local ok, err = pcall(function()
                for _, lang in ipairs({
                    "go", "gomod", "gosum", "lua"
                }) do
                    assert(
                        vim.treesitter.language.add(lang),
                        "Missing parser: " .. lang
                    )
                end
            end)

            if not ok then
                io.stderr:write(tostring(err) .. "\n")
                vim.cmd("cquit")
            end
        ' \
        -c 'qa!'
}

healthcheck_mason() {
    local executable

    for executable in lua-language-server stylua; do
        [[ -x "$DATA_DIR/mason/bin/$executable" ]] ||
            return 1
    done
}

healthcheck_launcher() {
    local launcher="$BIN_DIR/govim"

    [[ -x "$launcher" ]] || return 1

    bash -n "$launcher" || return 1

    "$launcher" --version >/dev/null 2>&1
}

healthcheck_startup() {
    "$BIN_DIR/govim" \
        --headless \
        -i NONE \
        -c 'lua
            local ok, err = pcall(function()
                assert(vim.env.NVIM_APPNAME == "govim")

                assert(
                    package.loaded["config"],
                    "Configuration was not loaded"
                )

                assert(
                    package.loaded["plugins"],
                    "Plugins were not loaded"
                )

                assert(
                    package.loaded["lsp"],
                    "LSP configuration was not loaded"
                )

                assert(
                    package.loaded["keymap"],
                    "Keymaps were not loaded"
                )
            end)

            if not ok then
                io.stderr:write(tostring(err) .. "\n")
                vim.cmd("cquit")
            end
        ' \
        -c 'qa!'
}

healthcheck_run() {
    local name="$1"
    shift

    local started="$SECONDS"
    local elapsed

    printf '\n==> Healthcheck: %s\n' "$name" >> "$INSTALL_LOG"

    if "$@" >> "$INSTALL_LOG" 2>&1; then
        elapsed="$(progress_duration "$((SECONDS - started))")"

        progress_complete "$name" "Verified" "-" "$elapsed"
    else
        elapsed="$(progress_duration "$((SECONDS - started))")"

        progress_row "$name" "Failed" "-" "$elapsed"

        printf '  Log: %s\n' "$INSTALL_LOG"

        return 1
    fi
}

run_healthcheck() {
    progress_section "Healthcheck" 9

    healthcheck_run "System dependencies" healthcheck_system ||
        die "System dependencies check failed"

    healthcheck_run "Version compatibility" healthcheck_versions ||
        die "Version compatibility check failed"

    healthcheck_run "Go tools" healthcheck_go_tools ||
        die "Go tools check failed"

    healthcheck_run "Configuration" healthcheck_configuration ||
        die "Configuration check failed"

    healthcheck_run "Neovim plugins" healthcheck_plugins ||
        die "Plugin check failed"

    healthcheck_run "Tree-sitter parsers" healthcheck_parsers ||
        die "Tree-sitter check failed"

    healthcheck_run "Mason packages" healthcheck_mason ||
        die "Mason check failed"

    healthcheck_run "Launcher" healthcheck_launcher ||
        die "Launcher check failed"

    healthcheck_run "GoVim startup" healthcheck_startup ||
        die "GoVim startup failed"

    progress_summary "Healthcheck passed"
}
