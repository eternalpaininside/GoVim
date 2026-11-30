local model = require("coverage.history")
local get_name = model.snapshot_name
local matches_filter = model.matches_filter
local scope_key = model.scope_key
local calculate_deltas = model.deltas
local get_entries = model.select_entries
local get_best = model.best
local get_latest = model.latest

local M = {}

local history = require("coverage.history")
local ui = require("core.ui")

local sort_modes = {
	{ name = "Newest first",     value = "newest" },
	{ name = "Oldest first",     value = "oldest" },
	{ name = "Highest coverage", value = "highest" },
	{ name = "Lowest coverage",  value = "lowest" },
	{ name = "Name",             value = "name" },
}

local filter_modes = {
	{ name = "All",             value = "all" },
	{ name = "Project",         value = "project" },
	{ name = "Package",         value = "package" },
	{ name = "Named snapshots", value = "named" },
}

local function notify(message, level)
	vim.notify(
		message,
		level or vim.log.levels.INFO,
		{ title = "Coverage History" }
	)
end

local function coverage_color(stats)
	if stats.statements == 0 then
		return "muted"
	elseif stats.percent >= 80 then
		return "green"
	elseif stats.percent >= 50 then
		return "yellow"
	end

	return "red"
end

local function format_percent(stats)
	if stats.statements == 0 then
		return "N/A"
	end

	return string.format(
		"%.1f%%",
		stats.percent
	)
end

function M.open(root)
	if not root then
		notify("Go module not found", vim.log.levels.WARN); return
	end
	local state = {
		root = root,
		sort = "newest",
		filter = "all",
		source_win = vim.api.nvim_get_current_win(),
	}
	local function stat(which)
		local entry
		if which == "best" then
			entry = get_best(state.entries)
		else
			entry = get_latest(state.entries)
		end

		return entry and format_percent(entry.stats)
			or "N/A", entry and coverage_color(entry.stats)
			or "muted"
	end
	local function delta(entry)
		return (state.deltas or {})[entry.id]
	end
	return ui.history({
		title = " Coverage History ",
		filetype = "go-coverage-history",
		width = 0.95,
		height = 0.85,
		state = state,
		heading = "COVERAGE HISTORY",
		header = {
			{ type = "text", text = "  Project: " .. vim.fs.basename(root) },
			{ type = "text", text = function() return "  Snapshots: " .. #state.entries end },
			{
				type = "text",
				text = function() return "  Latest project coverage: " .. stat("latest") end,
				color = function()
					local _, color = stat("latest"); return color
				end
			},
			{
				type = "text",
				text = function() return "  Best project coverage: " .. stat("best") end,
				color = function()
					local _, color = stat("best"); return color
				end
			},
			{
				type = "text",
				color = "muted",
				text = function()
					return "  Sort: " .. state.sort .. "    Filter: " .. state.filter
				end
			},
		},
		rows = function()
			state.deltas = calculate_deltas(state.entries); return get_entries(state)
		end,
		columns = {
			{
				key = "name",
				label = "SNAPSHOT",
				flex = 1,
				value = function(entry)
					local active = require("coverage").get_result(root)

					return (active and active.history_id == entry.id
						and "● " or "  ") .. get_name(entry)
				end
			},
			{ key = "scope", label = "SCOPE", width = 10, align = "right" },
			{
				key = "statements",
				label = "STMTS",
				width = 10,
				align = "right",
				value = function(e)
					return e.stats
						.statements
				end
			},
			{
				key = "covered",
				label = "COVERED",
				width = 10,
				align = "right",
				color = "green",
				value = function(
					e)
					return e.stats.covered
				end
			},
			{
				key = "coverage",
				label = "COVERAGE",
				width = 10,
				align = "right",
				value = function(e) return format_percent(e.stats) end,
				color = function(_, e) return coverage_color(e.stats) end
			},
			{
				key = "delta",
				label = "DELTA",
				width = 10,
				align = "right",
				value = delta,
				format = function(v) return v and string.format("%+.1f pp", v) or "N/A" end,
				color = function(v) return v and (v > 0.0001 and "green" or v < -0.0001 and "red") or "muted" end
			},
		},
		table = { id = "entries", controls = false },
		footer = "Enter Open · a Activate · n Rename · d Delete · D Clear · s Sort · f Filter · q Close",
		sort_modes = sort_modes,
		filter_modes = filter_modes,
		load = function() return history.list(root) end,
		open = function(entry) require("coverage").open_history_entry(entry) end,
		activate = function(entry) return require("coverage").activate_history_entry(entry) end,
		rename = function(entry, name) return history.rename(entry, name) end,
		remove_error = false,
		remove = function(entry) return require("coverage").delete_history_entry(entry) end,
		clear = function() require("coverage").clear_history(root) end,
		name = get_name,
		error = function(err) notify(err, vim.log.levels.ERROR) end,

	})
end

return M
