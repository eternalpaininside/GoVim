local M = {}

local format = require("go_tools.pprof.ui.format")
local empty = require("go_tools.pprof.ui.empty")

local function visible_rows(session)
	local rows = {}

	for _, row in ipairs(session.rows) do
		if not session.hide_runtime
			or not row.runtime then
			rows[#rows + 1] = row
		end
	end

	return rows
end

function M.components(session, callbacks)
	if not session.context then
		return empty.components()
	end

	local rows = visible_rows(session)

	return {
		format.heading("PROFILE FUNCTIONS"),

		format.metric(
			"Metric",
			session.context.kind.name,
			"cyan"
		),

		format.metric(
			"Runtime",
			session.hide_runtime
			and "Hidden"
			or "Visible"
		),

		format.metric(
			"Functions",
			string.format(
				"%d / %d",
				#rows,
				#session.rows
			)
		),

		{ type = "space" },

		{
			type = "table",
			id = "functions",

			rows = rows,
			row_id = "id",
			columns = format.columns(),

			sortable = true,
			filterable = true,

			sort = "flat_percent",
			descending = true,

			on_select = callbacks.source,
		},

		{ type = "space" },

		format.heading("COLUMN DESCRIPTION"),

		format.metric(
			"Self",
			"Direct resource usage"
		),

		format.metric(
			"Self %",
			"Direct share of the full profile"
		),

		format.metric(
			"Total",
			"Usage including called functions"
		),

		format.metric(
			"Total %",
			"Cumulative share of the full profile"
		),

		{ type = "space" },

		{
			type = "segments",
			items = {
				{
					text = "  Low: <10%    ",
					color = "green",
				},
				{
					text = "Medium: 10-30%    ",
					color = "yellow",
				},
				{
					text = "High: >=30%",
					color = "red",
				},
			},
		},
	}
end

function M.tab(session, callbacks)
	return {
		id = "functions",
		label = "Functions",
		navigation = "selectable",

		components = function()
			return M.components(session, callbacks)
		end,

		actions = {
			h = {
				handler = function()
					session.hide_runtime =
						not session.hide_runtime

					return true
				end,
			},
		},

		footer = function()
			return "Tab Switch | Enter Source"
				.. " | s Sort | d Direction"
				.. " | f Filter | F Reset"
				.. " | h Runtime"
				.. callbacks.footer()
		end,
	}
end

return M
