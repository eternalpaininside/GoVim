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

	progress_section \
		"GoVim configuration" \
		"$((${#CONFIG_FILES[@]} + ${#CONFIG_DIRECTORIES[@]}))"    

	if [[ -e "$CONFIG_DIR" || -L "$CONFIG_DIR" ]]; then
		if (( INSTALL_RESUMING != 1 )); then
			die "Configuration already exists: $CONFIG_DIR"
		fi

		if [[ -L "$CONFIG_DIR" || ! -d "$CONFIG_DIR" ]]; then
			die "Invalid configuration directory: $CONFIG_DIR"
		fi

		for file in "${CONFIG_FILES[@]}"; do
			[[ -s "$CONFIG_DIR/$file" ]] ||
				die "Missing configuration file: $file"

			cmp -s "$ROOT_DIR/$file" "$CONFIG_DIR/$file" ||
				die "Configuration file differs: $file"

			progress_skip "$file"
		done

		for directory in "${CONFIG_DIRECTORIES[@]}"; do
			[[ -d "$CONFIG_DIR/$directory" ]] ||
				die "Missing configuration directory: $directory"

			diff -qr \
				"$ROOT_DIR/$directory" \
				"$CONFIG_DIR/$directory" \
				>> "$INSTALL_LOG" 2>&1 ||
				die "Configuration directory differs: $directory"

			progress_skip "$directory/"
		done

		progress_summary "Configuration recovered"
		return 0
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

	INSTALL_TEMP_PATH="$staging_dir"

    for file in "${CONFIG_FILES[@]}"; do
        if ! cp "$ROOT_DIR/$file" "$staging_dir/"; then
            rm -rf "$staging_dir"
            die "Failed to copy $file"
        fi

        progress_complete \
			"$file" \
			"Copied" \
			"$(progress_size "$staging_dir/$file")"    
	done

    for directory in "${CONFIG_DIRECTORIES[@]}"; do
        if ! cp -R "$ROOT_DIR/$directory" "$staging_dir/"; then
            rm -rf "$staging_dir"
            die "Failed to copy $directory"
        fi

        progress_complete \
			"$directory/" \
			"Copied" \
			"$(progress_size "$staging_dir/$directory")"    
	done

    if ! mv "$staging_dir" "$CONFIG_DIR"; then
        rm -rf "$staging_dir"
        die "Failed to install configuration"
    fi

	INSTALL_TEMP_PATH=""
	progress_summary "Configuration installed"
}

plugin_is_installed() {
    local name="$1"
    local path="$DATA_DIR/site/pack/core/opt/$name"

    [[ -d "$path/.git" ]] || return 1

    git -C "$path" rev-parse --verify HEAD \
        >/dev/null 2>&1 || return 1

    git -C "$path" cat-file -e 'HEAD^{tree}' \
        >/dev/null 2>&1 || return 1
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

    progress_section "Neovim plugins" "$total"

    progress_run_plugins "$plugins" \
        env NVIM_APPNAME="$APP_NAME" \
			GIT_TRACE2_PERF="$STATE_DIR/git-performance.log" \
        nvim --headless \
        --cmd "set shortmess+=I" \
        --cmd "lua vim.g.govim_bootstrap = true" \
        -u "$CONFIG_DIR/init.lua" \
        "+qa!" ||
        die "Failed to bootstrap Neovim plugins"
}

parser_is_installed() {
    local parser="$1"
    local path="$DATA_DIR/site/parser/$parser.so"

    [[ -s "$path" ]] || return 1

    env NVIM_APPNAME="$APP_NAME" \
        GOVIM_PARSER="$parser" \
        GOVIM_PARSER_PATH="$path" \
        nvim --headless -u NONE -i NONE \
        -c 'lua
            local ok, loaded = pcall(
                vim.treesitter.language.add,
                vim.env.GOVIM_PARSER,
                { path = vim.env.GOVIM_PARSER_PATH }
            )

            if not ok or not loaded then
                vim.cmd("cquit")
            end
        ' \
        -c 'qa!' >> "$INSTALL_LOG" 2>&1
}

bootstrap_parsers() {
    local parser
    local parsers=(go gomod gosum lua)

    progress_section \
        "Tree-sitter parsers" \
        "${#parsers[@]}"

    for parser in "${parsers[@]}"; do
		if parser_is_installed "$parser"; then
			progress_complete \
				"$parser" \
				"Already installed" \
				"$(progress_size "$DATA_DIR/site/parser/$parser.so")"

			continue
		fi

		progress_run \
            "$parser" \
            "$DATA_DIR/site/parser/$parser.so" \
            env NVIM_APPNAME="$APP_NAME" \
                GOVIM_PARSER="$parser" \
            nvim --headless -u NONE -i NONE \
                -c 'lua local ok, err = pcall(function()
                    vim.cmd.packadd("nvim-treesitter")
                    local lang = vim.env.GOVIM_PARSER

                    require("nvim-treesitter")
                        .install({lang}, { force = true })
						:wait(300000)

					local path = vim.fn.stdpath("data")
						.. "/site/parser/"
						.. lang
						.. ".so"

                    assert(
						vim.treesitter.language.add(lang, { path = path }),
						"Failed to load parser: " .. lang
					)
                end)

                if not ok then
                    io.stderr:write(tostring(err) .. "\n")
                    vim.cmd("cquit")
                end' \
                -c 'qa!' ||
            die "Failed to install parser: $parser"
    done

    progress_summary "Parsers installed"
}

mason_package_is_installed() {
    local package="$1"
    local path="$DATA_DIR/mason/packages/$package"
    local executable="$DATA_DIR/mason/bin/$package"

    [[ -d "$path" ]] || return 1
    [[ -x "$executable" ]] || return 1

    "$executable" --version \
        >> "$INSTALL_LOG" 2>&1
}

bootstrap_mason() {
    local package

    local packages=(
        lua-language-server
        stylua
    )

    progress_section \
        "Mason packages" \
        "${#packages[@]}"

    for package in "${packages[@]}"; do
		if mason_package_is_installed "$package"; then
			progress_complete \
				"$package" \
				"Already installed" \
				"$(progress_size "$DATA_DIR/mason/packages/$package")"

			continue
		fi

        progress_run \
            "$package" \
            "$DATA_DIR/mason/packages/$package" \
            env NVIM_APPNAME="$APP_NAME" \
                GOVIM_MASON_PACKAGE="$package" \
            nvim --headless -u NONE -i NONE \
                -c 'lua
                    vim.cmd.packadd("mason.nvim")
                    require("mason").setup({})

                    vim.cmd(
                        "MasonInstall " ..
                        vim.env.GOVIM_MASON_PACKAGE
                    )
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
    done

    progress_summary "Mason packages installed"
}
