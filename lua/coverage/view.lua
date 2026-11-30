local ui = require("core.ui")
local functional = require("core.ui.functional")
local table_component = require("core.ui.components.table")
local config = require("coverage.config").statistics

local M = {}

local sort_modes = {
	{ label = "Name",                 value = "name" },
	{ label = "Coverage ascending",   value = "coverage_asc" },
	{ label = "Coverage descending",  value = "coverage_desc" },
	{ label = "Statements",           value = "statements" },
	{ label = "Uncovered statements", value = "uncovered" },
}

local filter_modes = {
	{ label = "All",                 value = "all" },
	{ label = "Incomplete coverage", value = "incomplete" },
	{ label = "Fully covered",       value = "covered" },
	{ label = "Not covered",         value = "uncovered" },
}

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
	elseif stats.statements == 0 then
		return false
	elseif filter == "incomplete" then
		return stats.uncovered > 0
	elseif filter == "covered" then
		return stats.uncovered == 0
	elseif filter == "uncovered" then
		return stats.covered == 0
	end

	return true
end

local function compare(a, b, mode)
	local sa, sb = a.stats, b.stats

	if mode == "coverage_asc" then
		if sa.percent ~= sb.percent then
			return sa.percent < sb.percent
		end
	elseif mode == "coverage_desc" then
		if sa.percent ~= sb.percent then
			return sa.percent > sb.percent
		end
	elseif mode == "statements" then
		if sa.statements ~= sb.statements then
			return sa.statements > sb.statements
		end
	elseif mode == "uncovered" then
		if sa.uncovered ~= sb.uncovered then
			return sa.uncovered > sb.uncovered
		end
	end

	return a.name < b.name
end

local function breadcrumb(state)
	local parts = {}

	for _, frame in ipairs(state.stack) do
		parts[#parts + 1] = frame.node.name
	end

	parts[#parts + 1] = state.node.name

	return table.concat(parts, " / ")
end

local function open_source(item, screen)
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

	if not file or vim.fn.filereadable(file) ~= 1 then
		return
	end

	local state = screen.state

	if item.kind == "function" or item.kind == "method" then
		local report = state.report

		local result = {
			root = report.root,
			module = report.module,
			hashes = report.hashes,
		}

		local profile_path = item.profile_path

		if not profile_path and state.node.kind == "file" then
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

	screen:close()

	if vim.api.nvim_win_is_valid(state.source_win) then
		vim.api.nvim_set_current_win(state.source_win)
	end

	vim.cmd("edit " .. vim.fn.fnameescape(file))

	if item.row then
		vim.api.nvim_win_set_cursor(
			0,
			{ item.row, item.col or 0 }
		)

		vim.cmd("normal! zvzz")
	end
end

local function select_first(screen)
	table_component.select_first(
		{ id = "coverage" },
		screen
	)
end

local function enter(item, screen)
	if item.kind == "function" or item.kind == "method" then
		open_source(item, screen)
		return
	end

	local state = screen.state

	state.stack[#state.stack + 1] = {
		node = state.node,
		selected = screen:selected_id(),
	}

	screen:set("node", item)

	select_first(screen)
end

local function back(screen)
	local state = screen.state
	local previous = table.remove(state.stack)

	if not previous then
		return
	end

	screen:set("node", previous.node)

	for row, id in pairs(screen.document.ids) do
		if id == previous.selected then
			vim.api.nvim_win_set_cursor(
				screen.window.win,
				{ row, 0 }
			)
			return
		end
	end

	select_first(screen)
end

local function refresh(screen)
	local state = screen.state

	screen:close()

	if vim.api.nvim_win_is_valid(state.source_win) then
		vim.api.nvim_set_current_win(state.source_win)
	end

	require("coverage").run(
		state.report.scope or "project",
		function()
			require("coverage").summary()
		end
	)
end

local function summary_components()
	return {
		{
			type = "heading",
			text = "GO COVERAGE REPORT",
		},
		{
			type = "text",
			text = function(state)
				return "  " .. breadcrumb(state)
			end,
		},
		{
			type = "space",
		},
		{
			type = "text",
			text = function(state)
				return "  Coverage: "
					.. format_percent(state.node.stats)
			end,
			color = function(state)
				return coverage_color(state.node.stats)
			end,
		},
		{
			type = "text",
			text = function(state)
				local s = state.node.stats

				return string.format(
					"  Statements: %d    Covered: %d    Uncovered: %d",
					s.statements,
					s.covered,
					s.uncovered
				)
			end,
		},
		{
			type = "text",
			visible = function()
				return config.show_progress_bar
			end,
			text = function(state, screen)
				return "  " .. functional.bar(
					state.node.stats.percent,
					100,
					math.max(
						1,
						math.min(50, screen.window:size().width - 6)
					),
					"━",
					"─"
				)
			end,
			color = function(state)
				return coverage_color(state.node.stats)
			end,
		},
		{
			type = "space",
		},
		{
			type = "text",
			visible = function(state)
				return state.node.kind == "project"
			end,
			text = function(state)
				local c = state.report.counts

				return string.format(
					"  Packages: %d    Files: %d    Functions: %d    Methods: %d",
					c.packages,
					c.files,
					c.functions,
					c.methods
				)
			end,
		},
		{
			type = "text",
			color = "muted",
			visible = function(state)
				return state.node.kind == "project"
			end,
			text = function(state)
				return "  Scope: "
					.. (state.report.scope or "project")
			end,
		},
		{
			type = "text",
			color = "yellow",
			visible = function(state)
				local c = state.report.counts

				return state.node.kind == "project"
					and (
						c.stale_files > 0
						or c.unavailable_files > 0
					)
			end,
			text = function(state)
				local c = state.report.counts

				return string.format(
					"  Stale files: %d    Unavailable: %d",
					c.stale_files,
					c.unavailable_files
				)
			end,
		},
		{
			type = "text",
			color = "yellow",
			visible = function(state)
				return not not state.node.stale
			end,
			text = "  Source modified. Run coverage again.",
		},
		{
			type = "text",
			color = "red",
			visible = function(state)
				return not not state.node.error
			end,
			text = function(state)
				return "  " .. state.node.error
			end,
		},
		{
			type = "text",
			color = "yellow",
			visible = function(state)
				local s = state.node.unassigned

				return s ~= nil and s.statements > 0
			end,
			text = function(state)
				return "  Unassigned statements: "
					.. state.node.unassigned.statements
			end,
		},
		{
			type = "space",
		},
		{
			type = "separator",
		},
	}
end

local function stat_column(key, label, color)
	return {
		key = key,
		label = label,
		width = 10,
		align = "right",
		color = color,

		value = function(row)
			return row.stats[key]
		end,
	}
end

local function coverage_table()
	return {
		type = "table",
		id = "coverage",

		rows = function(state)
			return get_children(state.node)
		end,

		row_id = function(row)
			return table.concat({
				row.kind or "",
				row.file or row.path or "",
				row.name or "",
				tostring(row.row or ""),
				tostring(row.col or ""),
			}, ":")
		end,

		columns = {
			{
				key = "name",
				flex = 1,

				label = function(state)
					local labels = {
						project = "PACKAGE",
						package = "FILE",
						file = "FUNCTION / METHOD",
					}

					return labels[state.node.kind] or "NAME"
				end,

				value = function(row)
					if row.stale then
						return row.name .. " [stale]"
					elseif row.error then
						return row.name .. " [unavailable]"
					end

					return row.name
				end,

				color = function(_, row)
					if row.stale or row.error then
						return "yellow"
					end

					return "text"
				end,
			},

			stat_column("statements", "STMTS", "text"),
			stat_column("covered", "COVERED", "green"),
			stat_column("uncovered", "UNCOVERED", "red"),

			{
				key = "coverage",
				label = "COVERAGE",
				width = 10,
				align = "right",

				value = function(row)
					return format_percent(row.stats)
				end,

				color = function(_, row)
					return coverage_color(row.stats)
				end,
			},
			{
				key = "progress",
				label = "",
				width = 14,

				visible = function(_, screen)
					return config.show_progress_bar
						and screen.window:size().width >= 100
				end,

				value = function(row)
					return functional.bar(
						row.stats.percent,
						100,
						14,
						"━",
						"─"
					)
				end,

				color = function(_, row)
					return coverage_color(row.stats)
				end,
			},
		},

		sortable = true,
		filterable = true,

		restrict_navigation = true,
		reset_selection = true,
		sort_direction = false,

		sort_modes = sort_modes,
		filter_modes = filter_modes,

		default_sort = {
			key = config.default_sort,
		},

		default_filter = config.default_filter,

		compare = compare,
		filter = matches_filter,

		on_select = enter,

		on_open = function(item, screen)
			if not item and screen.state.node.kind == "file" then
				item = screen.state.node
			end

			open_source(item, screen)
		end,
	}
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

	local components = summary_components()

	components[#components + 1] = coverage_table()

	components[#components + 1] = {
		type = "space",
	}

	components[#components + 1] = {
		type = "text",
		color = "muted",
		text = "  Enter: Open   BS: Back   s: Sort   f: Filter",
	}

	components[#components + 1] = {
		type = "text",
		color = "muted",
		text = "  o: Source     r: Run     q: Close",
	}

	local screen = ui.open({
		title = " Go Coverage ",
		filetype = "go-coverage",

		width = 0.95,
		height = 0.90,

		state = {
			report = report,
			node = report,
			stack = {},
			source_win = vim.api.nvim_get_current_win(),
		},

		components = components,

		actions = {
			["<BS>"] = back,
			r = refresh,
		},
	})

	select_first(screen)

	return screen
end

return M
