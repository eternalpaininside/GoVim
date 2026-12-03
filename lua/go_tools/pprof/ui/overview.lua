local M = {}

local format = require("go_tools.pprof.ui.format")
local empty = require("go_tools.pprof.ui.empty")

local function top_functions(rows, limit)
	local sorted = vim.list_extend({}, rows)

	table.sort(sorted, function(a, b)
		if a.flat_percent == b.flat_percent then
			return a.name < b.name
		end

		return a.flat_percent > b.flat_percent
	end)

	local result = {}

	for i = 1, math.min(limit, #sorted) do
		result[#result + 1] = sorted[i]
	end

	return result
end

local function distribution(rows)
	local runtime = 0
	local other = 0

	for _, row in ipairs(rows) do
		if row.runtime then
			runtime = runtime + row.flat_percent
		else
			other = other + row.flat_percent
		end
	end

	local items = {
		{
			label = "Runtime",
			value = runtime,
			color = "purple",
		},
		{
			label = "Other functions",
			value = other,
			color = "cyan",
		},
	}

	local remaining = math.max(
		0,
		100 - runtime - other
	)

	if remaining >= 0.1 then
		items[#items + 1] = {
			label = "Unaccounted",
			value = remaining,
			color = "muted",
		}
	end

	return {
		type = "distribution",
		mode = "stacked",
		legend_columns = 3,
		items = items,
	}
end

function M.components(session, callbacks)
	if not session.context then
		return empty.components()
	end

	local context = session.context
	local metadata = session.metadata
	local rows = session.rows

	local cards = {
		{
			label = "Functions",
			value = #rows,
			color = "cyan",
		},
		{
			label = "Total samples",
			value = metadata.total or "N/A",
			color = "blue",
		},
		{
			label = "Coverage",
			value = metadata.coverage or "N/A",
			color = "green",
		},
	}

	if context.kind.sample == "cpu" then
		cards[#cards + 1] = {
			label = "CPU usage",
			value = metadata.usage or "N/A",
			color = "purple",
		}
	end

	return {
		format.metric(
			"Benchmark",
			context.benchmark,
			"blue"
		),

		format.metric(
			"Profile",
			context.kind.name,
			"cyan"
		),

		format.metric(
			"Metric",
			context.kind.sample
		),

		{ type = "space" },

		{
			type = "cards",
			columns = #cards,
			large = true,
			items = cards,
		},

		{ type = "space" },

		format.heading("RESOURCE DISTRIBUTION"),

		distribution(rows),

		{ type = "space" },

		{
			type = "table",
			id = "top_functions",
			title = "TOP 10 HOT FUNCTIONS",

			rows = top_functions(rows, 10),
			row_id = "id",
			columns = format.columns(),

			show_status = false,

			on_select = callbacks.source,
		},

		{ type = "space" },
		{ type = "separator" },
		{ type = "space" },

		format.heading("PROFILE INFORMATION"),

		format.metric("Duration", metadata.duration),
		format.metric("Samples", metadata.samples),
		format.metric("Time", metadata.time),
		format.metric("Binary", context.binary),
		format.metric("Profile file", context.profile),
		format.metric("Directory", context.cwd),
	}
end

function M.tab(session, callbacks)
	return {
		id = "overview",
		label = "Overview",
		navigation = "selectable",

		components = function()
			return M.components(session, callbacks)
		end,

		footer = function()
			return "Tab Switch | Enter Source"
				.. callbacks.footer()
		end,
	}
end

return M
