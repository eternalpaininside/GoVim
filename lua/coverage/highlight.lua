local M = {}

local config = require("coverage.config").highlight
local namespace = vim.api.nvim_create_namespace(
	"go_coverage"
)

local state = {
	enabled = config.enabled,
	mode = config.mode,
	initialized = false,
}

local groups = {
	covered = {
		sign = "GoCoverageCoveredSign",
		line = "GoCoverageCoveredLine",
	},

	uncovered = {
		sign = "GoCoverageUncoveredSign",
		line = "GoCoverageUncoveredLine",
	},

	partial = {
		sign = "GoCoveragePartialSign",
		line = "GoCoveragePartialLine",
	},
}

local function should_highlight(covered, uncovered)
    if covered and uncovered then
        return config.show_partial
    elseif covered then
        return config.show_covered
    elseif uncovered then
        return config.show_uncovered
    end

    return false
end

local function define_highlights()
	local highlights = {
		GoCoverageCoveredSign = {
			fg = "#9ece6a",
		},

		GoCoverageUncoveredSign = {
			fg = "#f7768e",
		},

		GoCoveragePartialSign = {
			fg = "#e0af68",
		},

		GoCoverageCoveredLine = {
			bg = "#23352f",
		},

		GoCoverageUncoveredLine = {
			bg = "#3e2835",
		},

		GoCoveragePartialLine = {
			bg = "#393329",
		},
	}

	for name, options in pairs(highlights) do
		vim.api.nvim_set_hl(0, name, options)
	end
end

local function get_root(buf)
	local root = vim.fs.root(buf, "go.mod")

	if not root then
		return nil
	end

	return vim.uv.fs_realpath(root) or root
end

local function get_file_data(buf, result)
	local file = vim.api.nvim_buf_get_name(buf)

	file = vim.uv.fs_realpath(file) or file

	-- Absolute paths.
	if result.files[file] then
		return result.files[file]
	end

	-- Module-relative paths.
	local module = result.module

	if not module then
		return nil
	end

	local prefix = result.root .. "/"

	if file:sub(1, #prefix) ~= prefix then
		return nil
	end

	local relative = file:sub(#prefix + 1)

	local profile_path = module .. "/" .. relative

	return result.files[profile_path]
end

local function collect_lines(blocks, line_count)
	local lines = {}

	for _, block in ipairs(blocks) do
		local first = block.start_line
		local last = block.end_line

		-- Coverage ranges have an exclusive end.
		if block.end_col == 1 then
			last = last - 1
		end

		last = math.min(last, line_count)

		for line = math.max(first, 1), last do
			if not lines[line] then
				lines[line] = {
					covered = false,
					uncovered = false,
				}
			end

			if block.count > 0 then
				lines[line].covered = true
			else
				lines[line].uncovered = true
			end
		end
	end

	return lines
end

local function get_status(line)
	if line.covered and line.uncovered then
		return "partial"
	end

	if line.covered then
		return "covered"
	end

	return "uncovered"
end

function M.clear(buf)
	if vim.api.nvim_buf_is_valid(buf) then
		vim.api.nvim_buf_clear_namespace(
			buf,
			namespace,
			0,
			-1
		)
	end
end

function M.clear_all()
	for _, buf in ipairs(
		vim.api.nvim_list_bufs()
	) do
		if vim.api.nvim_buf_is_loaded(buf) then
			M.clear(buf)
		end
	end
end

function M.apply(buf)
	buf = buf or vim.api.nvim_get_current_buf()

	if not vim.api.nvim_buf_is_loaded(buf) then
		return
	end

	M.clear(buf)

	if not state.enabled then
		return
	end

	if vim.bo[buf].filetype ~= "go" then
		return
	end

	if vim.bo[buf].modified then
		return
	end

	local root = get_root(buf)

	if not root then
		return
	end

	local result = require("coverage").get_result(root)

	if not result then
		return
	end

	local file_data = get_file_data(buf, result)

	if not file_data then
		return
	end

	local history = require("coverage.history")

	if not history.is_fresh(
			result,
			file_data.path
		) then
		return
	end

	local lines = collect_lines(
		file_data.blocks,
		vim.api.nvim_buf_line_count(buf)
	)

	for line, coverage in pairs(lines) do
    if should_highlight(
        coverage.covered,
        coverage.uncovered
    ) then
        local status = get_status(coverage)
        local group = groups[status]

        local options = {
            priority = config.priority,
        }

        if state.mode == "sign"
            or state.mode == "both" then
            options.sign_text = "▎"
            options.sign_hl_group = group.sign
        end

        if state.mode == "background"
            or state.mode == "both" then
            options.line_hl_group = group.line
        end

        vim.api.nvim_buf_set_extmark(
            buf,
            namespace,
            line - 1,
            0,
            options
        )
    end
end
end

function M.refresh()
	for _, buf in ipairs(
		vim.api.nvim_list_bufs()
	) do
		if vim.api.nvim_buf_is_loaded(buf) then
			M.apply(buf)
		end
	end
end

function M.toggle()
    local enabled = not state.enabled

    local ok, err = require(
        "coverage.config"
    ).set(
        "highlight",
        "enabled",
        enabled
    )

    if not ok then
        vim.notify(
            err,
            vim.log.levels.ERROR
        )

        return
    end

    vim.notify(
        "Coverage highlighting: "
            .. (
                enabled
                    and "enabled"
                    or "disabled"
            ),

        vim.log.levels.INFO,

        { title = "Go Coverage" }
    )
end

function M.set_mode(mode)
    local ok, err = require(
        "coverage.config"
    ).set(
        "highlight",
        "mode",
        mode
    )

    if not ok then
        vim.notify(
            err,
            vim.log.levels.ERROR
        )
    end
end

function M.select_mode()
	local modes = {
		{ name = "Signs",      value = "sign" },
		{ name = "Background", value = "background" },
		{ name = "Both",       value = "both" },
	}

	require("core.ui").select({ items = modes, options = {
		prompt = "Coverage display mode",

		format_item = function(item)
			local active = item.value == state.mode

			return item.name
				.. (active and " (active)" or "")
		end,
	}, on_select = function(item)
		if item then
			M.set_mode(item.value)
		end
	end })
end

function M.setup()
	if state.initialized then
		return
	end

	state.initialized = true

	require("coverage.config").subscribe(
    function(section, key)
        if section ~= nil
            and section ~= "highlight" then
            return
        end

        if section == nil or key == "enabled" then
            state.enabled = config.enabled
        end

        if section == nil or key == "mode" then
            state.mode = config.mode
        end

        M.refresh()
    end
)

	define_highlights()

	local group = vim.api.nvim_create_augroup(
		"GoCoverageHighlight",
		{ clear = true }
	)

	vim.api.nvim_create_autocmd("ColorScheme", {
		group = group,

		callback = function()
			define_highlights()
		end,
	})

	vim.api.nvim_create_autocmd({
		"BufEnter",
		"BufWinEnter",
		"BufWritePost",
	}, {
		group = group,
		pattern = "*.go",

		callback = function(event)
			M.apply(event.buf)
		end,
	})

	vim.api.nvim_create_autocmd({
		"TextChanged",
		"TextChangedI",
	}, {
		group = group,
		pattern = "*.go",

		callback = function(event)
			M.clear(event.buf)
		end,
	})
end

return M
