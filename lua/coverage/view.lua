local ui = require("core.ui_v2")
local progress = require("core.ui_v2.components.progress")

local coverage = require("coverage")
local provider = require("coverage.provider")
local history = require("coverage.history")
local config = require("coverage.config")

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
	elseif stats.percent >= config.statistics.high_threshold then
		return "green"
	elseif stats.percent >= config.statistics.medium_threshold then
		return "yellow"
	end

	return "red"
end

local function format_percent(stats)
	if stats.statements == 0 then
		return "N/A"
	end

	return string.format(
		"%." .. config.statistics.precision .. "f%%",
		stats.percent
	)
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

local function notify(message)
	vim.notify(message, vim.log.levels.WARN, {
		title = "Go Coverage",
	})
end

local function open_source(item, context)
	if not item then
		return
	end

	if item.stale or item.error then
		notify("Source unavailable or outdated")
		return
	end

	local file = item.file or item.path

	if not file or vim.fn.filereadable(file) ~= 1 then
		notify("Source unavailable")
		return
	end

	if item.kind == "function" or item.kind == "method" then
		local profile_path = item.profile_path
			or context.current.profile_path

		if not profile_path
			or not history.is_fresh(
				context.data,
				profile_path
			) then
			notify("Coverage positions are outdated")
			return
		end
	end

	context.application:close()

	if vim.api.nvim_win_is_valid(context.source_win) then
		vim.api.nvim_set_current_win(context.source_win)
	end

	vim.cmd("edit " .. vim.fn.fnameescape(file))

	if item.row then
		local buf = vim.api.nvim_get_current_buf()

		local row = math.max(
			1,
			math.min(
				item.row,
				vim.api.nvim_buf_line_count(buf)
			)
		)

		local line = vim.api.nvim_buf_get_lines(
			buf,
			row - 1,
			row,
			false
		)[1] or ""

		local col = math.max(
			0,
			math.min(item.col or 0, #line)
		)

		vim.api.nvim_win_set_cursor(0, { row, col })
		vim.cmd("normal! zvzz")
	end
end

local function report_components(context)
	if not context.current then
		return {
			{
				type = "text",
				text = "  No coverage results. Press r to run.",
				color = "muted",
				selectable = true,
			},
		}
	end

	local node = context.current
	local stats = node.stats

	local settings = config.statistics

	local components = {
		{
			type = "heading",
			text = "GO COVERAGE REPORT",
		},
		{
			type = "text",
			color = "muted",

			bind = {
				text = {
					path = "breadcrumb",
					transform = function(value)
						return "  " .. value
					end,
				},
			},
		},
		{ type = "space" },
		{
			type = "cards",
			columns = 4,
			source = "current.stats",

			fields = {
				{
					key = "percent",
					label = "Coverage",

					format = function()
						return format_percent(stats)
					end,

					color = coverage_color(stats),
				},
				{
					key = "statements",
					label = "Statements",
					color = "cyan",
				},
				{
					key = "covered",
					label = "Covered",
					color = "green",
				},
				{
					key = "uncovered",
					label = "Uncovered",
					color = "red",
				},
			},
		},
		{ type = "space" },
	}

	local function add(component)
		components[#components + 1] = component
	end

	local function message(text, color)
		add({
			type = "text",
			text = "  " .. text,
			color = color or "muted",
		})
	end

	if settings.show_progress_bar
		and stats.statements > 0 then
		add({
			type = "progress",
			label = "Coverage",
			source = "current.stats.percent",
			maximum = 100,
			color = coverage_color(stats),

			format = function()
				return format_percent(stats)
			end,
		})
	end

	if node.kind == "project" then
		local counts = context.data.counts

		message(string.format(
			"Packages: %d    Files: %d    Functions: %d    Methods: %d",
			counts.packages,
			counts.files,
			counts.functions,
			counts.methods
		))

		message(
			"Scope: " .. (context.data.scope or "project")
		)

		if counts.stale_files > 0
			or counts.unavailable_files > 0 then
			message(string.format(
				"Stale files: %d    Unavailable: %d",
				counts.stale_files,
				counts.unavailable_files
			), "yellow")
		end
	end

	if node.stale then
		message(
			"Source modified. Run coverage again.",
			"yellow"
		)
	end

	if node.error then
		message(node.error, "red")
	end

	if node.unassigned
		and node.unassigned.statements > 0 then
		message(
			"Unassigned statements: "
			.. node.unassigned.statements,
			"yellow"
		)
	end

	add({ type = "space" })
	add({ type = "separator" })

	local labels = {
		project = "PACKAGE",
		package = "FILE",
		file = "FUNCTION / METHOD",
	}

	add({
		type = "table",
		id = "coverage",

		source = "children",
		hierarchical = true,

		sortable = true,
		filterable = true,
		reset_selection = true,

		sort_modes = sort_modes,
		filter_modes = filter_modes,

		sort = settings.default_sort,
		default_filter = settings.default_filter,

		compare = compare,
		filter = matches_filter,

		columns = {
			{
				key = "name",
				label = labels[node.kind] or "NAME",
				flex = 1,

				value = function(row)
					if row.stale then
						return row.name .. " [stale]"
					elseif row.error then
						return row.name .. " [unavailable]"
					end

					return row.name
				end,

				color = function(_, row)
					return (row.stale or row.error)
						and "yellow"
						or "text"
				end,
			},
			{
				key = "stats.statements",
				label = "STMTS",
				width = 10,
				align = "right",
			},
			{
				key = "stats.covered",
				label = "COVERED",
				width = 10,
				align = "right",
				color = "green",
			},
			{
				key = "stats.uncovered",
				label = "UNCOVERED",
				width = 10,
				align = "right",
				color = "red",
			},
			{
				key = "stats.percent",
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
					return settings.show_progress_bar
						and screen.window:size().width >= 100
				end,

				value = function(row)
					local filled, empty = progress.bar(
						row.stats.percent,
						100,
						14
					)

					return filled .. empty
				end,

				color = function(_, row)
					return coverage_color(row.stats)
				end,
			},
		},

		on_select = function(item)
			if item and (
					item.kind == "function"
					or item.kind == "method"
				) then
				open_source(item, context)
			end
		end,
	})

	return components
end

local function report_tab(root, report)
	return {
		id = "report",
		label = "Report",

		data = provider.report(root, report),

		footer = "Tab Switch | Enter Open | BS Back | s Sort | f Filter | o Source | r Run | q Close",

		components = report_components,

		actions = {
			o = {
				handler = function(context)
					local item = context.selected

					if not item
						and context.current
						and context.current.kind == "file" then
						item = context.current
					end

					open_source(item, context)
				end,
			},

			r = {
				handler = function(context)
					local scope = context.data
						and context.data.scope
						or "project"

					context.application:close()

					if vim.api.nvim_win_is_valid(
							context.source_win
						) then
						vim.api.nvim_set_current_win(
							context.source_win
						)
					end

					coverage.run(scope, function()
						coverage.summary()
					end)
				end,
			},
		},
	}
end

function M.open(report)
	local root = report and report.root
		or coverage.get_root()

	if not root then
		notify("Go module not found")
		return
	end

	return ui.application({
		title = "Go Coverage",
		filetype = "go-coverage",

		width = 0.95,
		height = 0.90,

		context = {
			root = root,
			source_win = vim.api.nvim_get_current_win(),
		},

		tabs = {
			report_tab(root, report),
		},
	})
end

return M
