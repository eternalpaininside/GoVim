#!/usr/bin/env bash

CONFIG_FILES=(
    init.lua
    nvim-pack-lock.json
)

CONFIG_DIRECTORIES=(
    lua
    lsp
    after
)

install_configuration() {
    local file
    local directory
    local staging_dir

	progress_section "GoVim configuration"
    
    if [[ -e "$CONFIG_DIR" || -L "$CONFIG_DIR" ]]; then
        die "Configuration already exists: $CONFIG_DIR"
    fi

    for file in "${CONFIG_FILES[@]}"; do
        if [[ ! -f "$ROOT_DIR/$file" ]]; then
            die "Missing configuration file: $file"
        fi
    done

    for directory in "${CONFIG_DIRECTORIES[@]}"; do
        if [[ ! -d "$ROOT_DIR/$directory" ]]; then
            die "Missing configuration directory: $directory"
        fi
    done

    mkdir -p "$CONFIG_HOME"

    staging_dir="$(mktemp -d "$CONFIG_HOME/.govim-install.XXXXXX")"

    for file in "${CONFIG_FILES[@]}"; do
        if ! cp "$ROOT_DIR/$file" "$staging_dir/"; then
            rm -rf "$staging_dir"
            die "Failed to copy $file"
        fi

        log_success "Copied $file"
    done

    for directory in "${CONFIG_DIRECTORIES[@]}"; do
        if ! cp -R "$ROOT_DIR/$directory" "$staging_dir/"; then
            rm -rf "$staging_dir"
            die "Failed to copy $directory"
        fi

        log_success "Copied $directory/"
    done

    if ! mv "$staging_dir" "$CONFIG_DIR"; then
        rm -rf "$staging_dir"
        die "Failed to install configuration"
    fi

    log_success "Configuration installed: $CONFIG_DIR"
}

bootstrap_plugins() {
    local total
	local plugins

	plugins="$(
		GOVIM_LOCK_FILE="$CONFIG_DIR/nvim-pack-lock.json" \
		nvim --headless -u NONE -i NONE \
			-c 'lua local f = assert(io.open(vim.env.GOVIM_LOCK_FILE, "r")); local data = vim.json.decode(f:read("*a")); f:close(); io.write(table.concat(vim.fn.sort(vim.tbl_keys(data.plugins)), "\n") .. "\n")' \
			-c 'qa!' 2>&1
	)" || die "Failed to read plugin list"

	total="$(printf '%s\n' "$plugins" | awk 'NF { n++ } END { print n+0 }')"

	if (( total == 0 )); then
		die "Plugin list is empty"
	fi

    progress_section "Neovim plugins"

    progress_run_plugins "$total" "$plugins" \
        env NVIM_APPNAME="$APP_NAME" \
			GIT_TRACE2_PERF="$STATE_DIR/git-performance.log" \
        nvim --headless \
        --cmd "set shortmess+=I" \
        --cmd "lua vim.g.govim_bootstrap = true" \
        -u "$CONFIG_DIR/init.lua" \
        "+qa!" ||
        die "Failed to bootstrap Neovim plugins"
}

bootstrap_parsers() {
    local parser
    local current=0
    local parsers=(go gomod gosum lua)
    local total="${#parsers[@]}"
    local started="$SECONDS"

    progress_section "Tree-sitter parsers"

    for parser in "${parsers[@]}"; do
        progress_run "$parser" \
            env NVIM_APPNAME="$APP_NAME" \
                GOVIM_PARSER="$parser" \
            nvim --headless -u NONE -i NONE \
                -c 'lua local ok, err = pcall(function()
                    vim.cmd.packadd("nvim-treesitter")
                    local lang = vim.env.GOVIM_PARSER
                    require("nvim-treesitter").install({lang}):wait(300000)
                    assert(vim.treesitter.language.add(lang))
                end)
                if not ok then
                    io.stderr:write(tostring(err) .. "\n")
                    vim.cmd("cquit")
                end' \
                -c 'qa!' ||
            die "Failed to install parser: $parser"

        current=$((current + 1))
    done

    progress_summary \
        "Parsers installed" \
        "$current" \
        "$total" \
        "$started"
}

bootstrap_mason() {
    local package
    local current=0
    local packages=(
        lua-language-server
        stylua
    )

    local total="${#packages[@]}"
    local started="$SECONDS"

    progress_section "Mason packages"

    for package in "${packages[@]}"; do
        progress_run "$package" \
            env NVIM_APPNAME="$APP_NAME" \
                GOVIM_MASON_PACKAGE="$package" \
            nvim --headless -u NONE -i NONE \
                -c 'lua
                    vim.cmd.packadd("mason.nvim")
                    require("mason").setup({})
                    vim.cmd("MasonInstall " .. vim.env.GOVIM_MASON_PACKAGE)
                ' \
                -c 'lua
                    local registry = require("mason-registry")
                    local package = registry.get_package(
                        vim.env.GOVIM_MASON_PACKAGE
                    )

                    if not package:is_installed() then
                        io.stderr:write(
                            "Package installation failed: "
                            .. package.name .. "\n"
                        )
                        vim.cmd("cquit")
                    end
                ' \
                -c 'qa!' ||
            die "Failed to install Mason package: $package"

        current=$((current + 1))
    done

    progress_summary \
        "Mason packages installed" \
        "$current" \
        "$total" \
        "$started"
}
