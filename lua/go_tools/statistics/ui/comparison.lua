local M = {}

local history = require("go_tools.statistics.history")
local comparison = require("go_tools.statistics.comparison")
local details = require("go_tools.statistics.ui.comparison_details")

local metrics = {
	{ "Code lines",              "code" },
	{ "Total lines",             "lines" },
	{ "Comments",                "comments" },
	{ "Blank lines",             "blank" },
	{ "Files",                   "files" },
	{ "Packages",                "packages" },
	{ "Functions",               "functions" },
	{ "Methods",                 "methods" },
	{ "Structs",                 "structs" },
	{ "Interfaces",              "interfaces" },
	{ "Other types",             "types" },
	{ "Constants",               "constants" },
	{ "Variables",               "variables" },
	{ "Tests",                   "tests" },
	{ "Benchmarks",              "benchmarks" },
	{ "Fuzz tests",              "fuzz_tests" },
	{ "Total complexity",        "complexity" },
	{ "Average complexity",      "average_complexity" },
	{ "Maximum complexity",      "max_complexity" },
	{ "Average function length", "average_function_length" },
	{ "Maximum function length", "max_function_length" },
	{ "Comment ratio (%)",       "comment_ratio" },
	{ "Test-to-code ratio (%)",  "test_ratio" },
	{ "Source size (bytes)",     "size" },
}

local function number(value)
	if type(value) ~= "number" then
		return "N/A"
	end

	if value % 1 == 0 then
		return string.format("%.0f", value)
	end

	return string.format("%.2f", value)
end

local function delta(value)
	if value == nil then
		return "N/A"
	end

	if value % 1 == 0 then
		return string.format("%+d", value)
	end

	return string.format("%+.2f", value)
end

local function delta_color(value)
	if not value or value == 0 then
		return "muted"
	end

	return value > 0 and "cyan" or "purple"
end

local function label(entry)
	return string.format(
		"%s | %s | %d LOC",
		entry.name or "Snapshot",
		os.date(
			"%d.%m.%Y %H:%M",
			entry.timestamp
		),
		entry.totals.code or 0
	)
end

local function select_snapshot(root, excluded, prompt, callback)
	local entries = {}

	for _, entry in ipairs(history.list(root)) do
		if entry.id ~= excluded then
			entries[#entries + 1] = entry
		end
	end

	if #entries == 0 then
		callback(nil, "No available snapshots")
		return
	end

	vim.ui.select(entries, {
		prompt = prompt,
		format_item = label,
	}, function(entry)
		callback(entry)
	end)
end

local function build_rows(data)
	local rows = {}

	for _, definition in ipairs(metrics) do
		local metric = data.totals[definition[2]]

		if metric
			and type(metric.before) == "number"
			and type(metric.after) == "number" then
			local change = metric.after - metric.before

			rows[#rows + 1] = {
				id = definition[2],
				name = definition[1],

				before = metric.before,
				after = metric.after,
				delta = change,

				percent = metric.before ~= 0
					and change / metric.before * 100
					or nil,
			}
		end
	end

	return rows
end

local function components(context, session)
	if not session.data then
		return {
			{
				type = "heading",
				text = "SNAPSHOT COMPARISON",
			},
			{
				type = "text",
				text = "  Select two snapshots to compare.",
				color = "muted",
			},
			{
				type = "text",
				text = "  Press c to select snapshots.",
				color = "cyan",
			},
		}
	end

	if session.view
		and session.view ~= "overview" then
		return details.components(session)
	end

	local data = session.data
	local cards = {}

	for _, definition in ipairs({
		{ "Code lines",  "code" },
		{ "Total lines", "lines" },
		{ "Files",       "files" },
		{ "Packages",    "packages" },
	}) do
		local metric = data.totals[definition[2]]

		if metric
			and type(metric.before) == "number"
			and type(metric.after) == "number" then
			local change = metric.after - metric.before

			cards[#cards + 1] = {
				label = definition[1],
				value = delta(change),

				description = number(metric.before)
					.. " → "
					.. number(metric.after),

				color = delta_color(change),
			}
		end
	end

	return {
		{
			type = "heading",
			text = "SNAPSHOT COMPARISON",
		},
		{
			type = "cards",
			columns = 2,

			items = {
				{
					label = "Base snapshot",
					value = session.before.name or "Snapshot",
					description = label(session.before),
					color = "muted",
				},
				{
					label = "Target snapshot",
					value = session.after.name or "Snapshot",
					description = label(session.after),
					color = "blue",
				},
			},
		},

		{ type = "space" },

		{
			type = "cards",
			columns = 4,
			large = true,
			items = cards,
		},

		{ type = "space" },

		{
			type = "heading",
			text = "METRIC CHANGES",
		},
		{
			type = "table",
			id = "comparison_metrics",

			rows = build_rows(data),
			row_id = "id",

			sortable = true,
			filterable = true,

			columns = {
				{
					key = "name",
					label = "METRIC",
					flex = 1,
				},
				{
					key = "before",
					label = "BASE",
					width = 14,
					align = "right",
					color = "muted",
					format = number,
				},
				{
					key = "after",
					label = "TARGET",
					width = 14,
					align = "right",
					format = number,
				},
				{
					key = "delta",
					label = "CHANGE",
					width = 14,
					align = "right",
					format = delta,
					color = delta_color,
				},
				{
					key = "percent",
					label = "CHANGE %",
					width = 14,
					align = "right",

					format = function(value)
						return value == nil and "N/A"
							or string.format("%+.2f%%", value)
					end,

					color = delta_color,
				},
			},
		},

		{
			type = "text",
			text = "  Change = Target - Base",
			color = "muted",
		},
	}
end

function M.select(root, session, baseline, context, done)
	local function select_target(before)
		select_snapshot(
			root,
			before.id,
			"Select target snapshot",
			function(after, err)
				if not after then
					done(false, err)
					return
				end

				if not context.application:valid() then
					done(false)
					return
				end

				local old, old_error = history.load(before)
				local new, new_error = history.load(after)

				if not old or not new then
					done(
						false,
						old_error or new_error
					)
					return
				end

				session.before = before
				session.after = after
				session.old = old
				session.new = new

				session.data = comparison.build(old, new)
				session.view = "overview"
				session.metric = "code"

				context.application:switch("comparison")

				done(true)
			end
		)
	end

	if baseline then
		select_target(baseline)
		return
	end

	select_snapshot(
		root,
		nil,
		"Select baseline snapshot",
		function(before, err)
			if not before then
				done(false, err)
				return
			end

			select_target(before)
		end
	)
end

function M.tab(result, session)
	return {
		id = "comparison",
		label = "Comparison",
		navigation = "free",

		components = function(context)
			return components(context, session)
		end,

		footer = function()
			local common = " | r Refresh | S Save"
				.. " | e Export | C Settings | q Close"

			if not session.data then
				return "Tab Switch | c Compare" .. common
			end

			if not session.view
				or session.view == "overview" then
				return "Tab Switch | c Compare | v View"
					.. " | w Swap | s Sort | f Filter"
					.. common
			end

			return "Tab Switch | v View | m Metric"
				.. " | Enter Expand | o Source"
				.. " | s Sort | f Filter"
				.. " | c Compare | w Swap"
				.. common
		end,
		actions = vim.tbl_extend(
			"force",
			details.actions(session),
			{
				c = {
					async = true,

					handler = function(_, context, done)
						M.select(
							result.root,
							session,
							nil,
							context,
							done
						)
					end,
				},

				w = {
					handler = function()
						if not session.data then
							return false
						end

						session.before, session.after =
							session.after, session.before

						session.old, session.new =
							session.new, session.old

						session.data = comparison.build(
							session.old,
							session.new
						)

						return true
					end,
				},
			}),
	}
end

return M
