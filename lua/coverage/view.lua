local M = {}

local config = require("coverage.config").statistics
local namespace = vim.api.nvim_create_namespace(
	"go_coverage_view"
)

local colors = {
	title = "#7aa2f7",
	text = "#c0caf5",
	muted = "#565f89",
	green = "#9ece6a",
	yellow = "#e0af68",
	red = "#f7768e",
}

local sort_modes = {
	{ name = "Name",                 value = "name" },
	{ name = "Coverage ascending",   value = "coverage_asc" },
	{ name = "Coverage descending",  value = "coverage_desc" },
	{ name = "Statements",           value = "statements" },
	{ name = "Uncovered statements", value = "uncovered" },
}

local filter_modes = {
	{ name = "All",                 value = "all" },
	{ name = "Incomplete coverage", value = "incomplete" },
	{ name = "Fully covered",       value = "covered" },
	{ name = "Not covered",         value = "uncovered" },
}

local function define_highlights()
	for name, color in pairs(colors) do
		vim.api.nvim_set_hl(
			0,
			"GoCoverageView_" .. name,
			{ fg = color }
		)
	end
end

local function coverage_color(stats)
	if stats.statements == 0 then
		return "muted"
	elseif stats.percent >= config.high_threshold then
		return "green"
	elseif stats.percent >= config.medium_threshold then
		return "yellow"
	end

	return "red"
end

local function format_percent(stats)
	if stats.statements == 0 then
		return "N/A"
	end

	return string.format(
		"%." .. config.precision .. "f%%",
		stats.percent
	)
end

local function progress_bar(percent, width)
	local filled = math.floor(
		percent / 100 * width + 0.5
	)

	filled = math.max(
		0,
		math.min(width, filled)
	)

	return string.rep("━", filled)
		.. string.rep("─", width - filled)
end

local function fit(text, width)
	local result = ""

	for i = 0, vim.fn.strchars(text) - 1 do
		local char = vim.fn.strcharpart(
			text, i, 1
		)

		if vim.fn.strdisplaywidth(
				result .. char
			) > width then
			break
		end

		result = result .. char
	end

	if result ~= text and width > 1 then
		while vim.fn.strdisplaywidth(result)
			>= width do
			result = vim.fn.strcharpart(
				result,
				0,
				vim.fn.strchars(result) - 1
			)
		end

		result = result .. "…"
	end

	return result .. string.rep(
		" ",
		math.max(
			0,
			width - vim.fn.strdisplaywidth(result)
		)
	)
end

local function get_children(node)
	if node.kind == "project" then
		return node.packages
	elseif node.kind == "package" then
		return node.files
	elseif node.kind == "file" then
		return node.functions
	end

	return {}
end

local function matches_filter(item, filter)
	local stats = item.stats

	if filter == "all" then
		return true
	end

	if stats.statements == 0 then
		return false
	end

	if filter == "incomplete" then
		return stats.uncovered > 0
	elseif filter == "covered" then
		return stats.uncovered == 0
	elseif filter == "uncovered" then
		return stats.covered == 0
	end

	return true
end

local function get_entries(node, state)
	local entries = {}

	for _, item in ipairs(get_children(node)) do
		if matches_filter(item, state.filter) then
			table.insert(entries, item)
		end
	end

	table.sort(entries, function(a, b)
		local sa = a.stats
		local sb = b.stats

		if state.sort == "coverage_asc" then
			if sa.percent ~= sb.percent then
				return sa.percent < sb.percent
			end
		elseif state.sort == "coverage_desc" then
			if sa.percent ~= sb.percent then
				return sa.percent > sb.percent
			end
		elseif state.sort == "statements" then
			if sa.statements ~= sb.statements then
				return sa.statements > sb.statements
			end
		elseif state.sort == "uncovered" then
			if sa.uncovered ~= sb.uncovered then
				return sa.uncovered > sb.uncovered
			end
		end

		return a.name < b.name
	end)

	return entries
end

local function get_breadcrumb(state)
	local parts = {}

	for _, frame in ipairs(state.stack) do
		table.insert(parts, frame.node.name)
	end

	table.insert(parts, state.node.name)

	return table.concat(parts, " / ")
end

local function get_mode_name(modes, value)
	for _, mode in ipairs(modes) do
		if mode.value == value then
			return mode.name
		end
	end

	return value
end

local function render(state)
	local buf = state.window.buf
	local win = state.window.win

	if not vim.api.nvim_buf_is_valid(buf)
		or not vim.api.nvim_win_is_valid(win) then
		return
	end

	local width = vim.api.nvim_win_get_width(win)
	local compact = width < 100
		or not config.show_progress_bar

	local bar_width = compact and 0 or 14
	local name_width = math.max(
		12,
		width - 49 - bar_width
	)

	local lines = {}
	local highlights = {}
	local row_map = {}

	local function add(text, color)
		table.insert(lines, text)

		if color then
			table.insert(highlights, {
				row = #lines - 1,
				start_col = 0,
				end_col = #text,
				color = color,
			})
		end

		return #lines
	end

	local function highlight(
		row, start_col, end_col, color
	)
		table.insert(highlights, {
			row = row - 1,
			start_col = start_col,
			end_col = end_col,
			color = color,
		})
	end

	local function separator()
		add(
			string.rep("─", math.max(1, width - 4)),
			"muted"
		)
	end

	local node = state.node
	local stats = node.stats

	add("")
	add("  GO COVERAGE REPORT", "title")
	add("  " .. get_breadcrumb(state), "text")
	add("")

	local coverage = "  Coverage: "
		.. format_percent(stats)

	local row = add(coverage)

	highlight(
		row,
		#"  Coverage: ",
		#coverage,
		coverage_color(stats)
	)

	add(string.format(
		"  Statements: %d    Covered: %d    Uncovered: %d",
		stats.statements,
		stats.covered,
		stats.uncovered
	), "text")

	if config.show_progress_bar then
		add(
			"  " .. progress_bar(
				stats.percent,
				math.min(50, width - 6)
			),
			coverage_color(stats)
		)
	end

	if node.kind == "project" then
		local counts = state.report.counts

		add("")
		add(string.format(
			"  Packages: %d    Files: %d    Functions: %d    Methods: %d",
			counts.packages,
			counts.files,
			counts.functions,
			counts.methods
		), "text")

		add(
			"  Scope: " .. (state.report.scope or "project"),
			"muted"
		)

		if counts.stale_files > 0
			or counts.unavailable_files > 0 then
			add(string.format(
				"  Stale files: %d    Unavailable: %d",
				counts.stale_files,
				counts.unavailable_files
			), "yellow")
		end
	end

	if node.stale then
		add(
			"  Source modified. Run coverage again.",
			"yellow"
		)
	end

	if node.error then
		add("  " .. node.error, "red")
	end

	if node.unassigned
		and node.unassigned.statements > 0 then
		add(string.format(
			"  Unassigned statements: %d",
			node.unassigned.statements
		), "yellow")
	end

	add("")
	separator()

	add(
		"  Sort: "
		.. get_mode_name(sort_modes, state.sort)
		.. "    Filter: "
		.. get_mode_name(filter_modes, state.filter),
		"muted"
	)

	add("")

	local label = "NAME"

	if node.kind == "project" then
		label = "PACKAGE"
	elseif node.kind == "package" then
		label = "FILE"
	elseif node.kind == "file" then
		label = "FUNCTION / METHOD"
	end

	add(
		"  "
		.. fit(label, name_width)
		.. string.format(
			"%10s %10s %10s %10s",
			"STMTS",
			"COVERED",
			"UNCOVERED",
			"COVERAGE"
		),
		"title"
	)

	separator()

	local entries = get_entries(node, state)

	local first_row = #lines + 1

	for _, item in ipairs(entries) do
		local s = item.stats

		local name = item.name

		if item.stale then
			name = name .. " [stale]"
		elseif item.error then
			name = name .. " [unavailable]"
		end

		local prefix = "  "
			.. fit(name, name_width)

		local statements = string.format(
			"%10d", s.statements
		)

		local covered = string.format(
			" %10d", s.covered
		)

		local uncovered = string.format(
			" %10d", s.uncovered
		)

		local percent = string.format(
			" %10s", format_percent(s)
		)

		local text = prefix
			.. statements
			.. covered
			.. uncovered
			.. percent

		if not compact then
			text = text .. "  "
				.. progress_bar(
					s.percent,
					bar_width
				)
		end

		local line = add(text)

		row_map[line] = item

		local offset = #prefix + #statements

		highlight(
			line,
			offset,
			offset + #covered,
			"green"
		)

		offset = offset + #covered

		highlight(
			line,
			offset,
			offset + #uncovered,
			"red"
		)

		offset = offset + #uncovered

		highlight(
			line,
			offset,
			#text,
			coverage_color(s)
		)

		if item.stale or item.error then
			highlight(
				line,
				0,
				#prefix,
				"yellow"
			)
		end
	end

	if #entries == 0 then
		add("  No matching entries", "muted")
	end

	add("")
	separator()

	add(
		"  Enter: Open   BS: Back   s: Sort   f: Filter",
		"muted"
	)

	add(
		"  o: Source     r: Run     q: Close",
		"muted"
	)

	add("")

	vim.bo[buf].modifiable = true

	vim.api.nvim_buf_set_lines(
		buf, 0, -1, false, lines
	)

	vim.api.nvim_buf_clear_namespace(
		buf, namespace, 0, -1
	)

	for _, hl in ipairs(highlights) do
		vim.api.nvim_buf_set_extmark(
			buf,
			namespace,
			hl.row,
			hl.start_col,
			{
				end_col = hl.end_col,
				hl_group = "GoCoverageView_"
					.. hl.color,
			}
		)
	end

	vim.bo[buf].modifiable = false

	state.row_map = row_map
	state.first_row = first_row
	state.last_row = first_row
		+ math.max(0, #entries - 1)

	local cursor = math.max(
		state.first_row,
		math.min(
			state.cursor or state.first_row,
			state.last_row
		)
	)

	vim.api.nvim_win_set_cursor(
		win,
		{ cursor, 0 }
	)
end

local function get_selected(state)
	local row = vim.api.nvim_win_get_cursor(
		state.window.win
	)[1]

	return state.row_map[row]
end

local function open_source(state, item)
	if not item then
		return
	end

	if item.stale or item.error then
		vim.notify(
			"Source unavailable or outdated",
			vim.log.levels.WARN
		)
		return
	end

	local file = item.file or item.path

	if not file
		or vim.fn.filereadable(file) ~= 1 then
		return
	end

	if item.kind == "function"
		or item.kind == "method" then
		local report = state.report

		local result = {
			root = report.root,
			module = report.module,
			hashes = report.hashes,
		}

		local profile_path = item.profile_path

		if not profile_path
			and state.node.kind == "file" then
			profile_path = state.node.profile_path
		end

		if not profile_path
			or not require("coverage.history").is_fresh(
				result,
				profile_path
			) then
			vim.notify(
				"Coverage positions are outdated",
				vim.log.levels.WARN
			)

			return
		end
	end

	state.window:close()

	if vim.api.nvim_win_is_valid(state.source_win) then
		vim.api.nvim_set_current_win(state.source_win)
	end

	vim.cmd(
		"edit " .. vim.fn.fnameescape(file)
	)

	if item.row then
		vim.api.nvim_win_set_cursor(
			0,
			{ item.row, item.col or 0 }
		)

		vim.cmd("normal! zvzz")
	end
end

local function enter(state)
	local item = get_selected(state)

	if not item then
		return
	end

	if item.kind == "function"
		or item.kind == "method" then
		open_source(state, item)
		return
	end

	table.insert(state.stack, {
		node = state.node,
		cursor = vim.api.nvim_win_get_cursor(
			state.window.win
		)[1],
	})

	state.node = item
	state.cursor = nil

	render(state)
end

local function back(state)
	local previous = table.remove(state.stack)

	if not previous then
		return
	end

	state.node = previous.node
	state.cursor = previous.cursor

	render(state)
end

local function select_mode(state, field, modes)
	vim.ui.select(modes, {
		prompt = field == "sort"
			and "Coverage sort"
			or "Coverage filter",

		format_item = function(item)
			return item.name
				.. (
					item.value == state[field]
					and " (active)"
					or ""
				)
		end,
	}, function(item)
		if not item then
			return
		end

		state[field] = item.value
		state.cursor = nil

		render(state)
	end)
end

local function move(state, direction)
	local win = state.window.win

	local row = vim.api.nvim_win_get_cursor(win)[1]

	row = math.max(
		state.first_row,
		math.min(
			row + direction,
			state.last_row
		)
	)

	vim.api.nvim_win_set_cursor(
		win, { row, 0 }
	)
end

function M.open(report)
	if not report then
		vim.notify(
			"No coverage results",
			vim.log.levels.WARN,
			{ title = "Go Coverage" }
		)

		return
	end

	define_highlights()

	local state = {
		report = report,
		node = report,
		stack = {},

		sort = config.default_sort,
		filter = config.default_filter,

		row_map = {},

		source_win = vim.api.nvim_get_current_win(),
	}

	local window = require("snacks").win({
		title = " Go Coverage ",
		title_pos = "center",

		position = "float",

		width = 0.95,
		height = 0.90,

		border = "rounded",

		enter = true,
		minimal = true,

		wo = {
			number = false,
			relativenumber = false,
			cursorline = true,
			signcolumn = "no",
			foldcolumn = "0",
			wrap = false,
		},

		bo = {
			buftype = "nofile",
			bufhidden = "wipe",
			swapfile = false,
			filetype = "go-coverage",
		},
	})

	state.window = window

	render(state)

	local function map(key, callback, desc)
		vim.keymap.set("n", key, callback, {
			buffer = window.buf,
			silent = true,
			nowait = true,
			desc = desc,
		})
	end

	map("<CR>", function()
		enter(state)
	end, "Open coverage entry")

	map("<BS>", function()
		back(state)
	end, "Previous coverage level")

	map("s", function()
		select_mode(state, "sort", sort_modes)
	end, "Sort coverage entries")

	map("f", function()
		select_mode(state, "filter", filter_modes)
	end, "Filter coverage entries")

	map("o", function()
		local item = get_selected(state)

		if state.node.kind == "file"
			and not item then
			item = state.node
		end

		open_source(state, item)
	end, "Open coverage source")

	map("j", function()
		move(state, 1)
	end, "Next coverage entry")

	map("k", function()
		move(state, -1)
	end, "Previous coverage entry")

	map("<Down>", function()
		move(state, 1)
	end, "Next coverage entry")

	map("<Up>", function()
		move(state, -1)
	end, "Previous coverage entry")

	map("r", function()
		window:close()

		if vim.api.nvim_win_is_valid(state.source_win) then
			vim.api.nvim_set_current_win(state.source_win)
		end

		require("coverage").run(
			report.scope or "project",
			function()
				require("coverage").summary()
			end
		)
	end, "Refresh coverage report")
end

return M
