local M = {}

local format = require("go_tools.pprof.ui.format")
local source = require("go_tools.pprof.source")

local function percentage(value, total)
	if total <= 0 then
		return 0
	end

	return source.parse_value(value)
		/ total * 100
end

local function value_color(value, row)
	local percent = percentage(value, row.total)

	if percent == 0 then
		return "muted"
	end

	return format.color(percent)
end

local function columns()
	return {
		{
			key = "number",
			label = "LINE",
			width = 7,
			align = "right",
			color = "muted",
		},
		{
			key = "flat",
			label = "SELF",
			width = 12,
			align = "right",
			color = value_color,
		},
		{
			key = "cumulative",
			label = "TOTAL",
			width = 12,
			align = "right",
			color = value_color,
		},
		{
			key = "percent",
			label = "TOTAL %",
			width = 10,
			align = "right",
			format = format.percent,
			color = format.color,
		},
		{
			key = "source",
			label = "SOURCE",
			flex = 1,
			color = "text",
		},
	}
end

local function message(text, color)
	return {
		{
			type = "text",
			text = "  " .. text,
			color = color or "muted",
			selectable = true,
		},
	}
end

function M.components(session, callbacks)
	if session.source_loading then
		return message(
			"Loading source profile...",
			"yellow"
		)
	end

	if session.source_error then
		return message(
			session.source_error:gsub("\n", " "),
			"red"
		)
	end

	local profile = session.source

	if not profile then
		return message(
			"Select a function in Overview or Functions."
		)
	end

	local components = {
		format.metric(
			"Function",
			profile.item.name,
			"cyan"
		),

		format.metric(
			"Self",
			profile.item.flat
		),

		format.metric(
			"Total",
			profile.item.cumulative
		),

		{ type = "space" },
		{ type = "separator" },
	}

	for index, routine in ipairs(profile.routines) do
		local total = source.parse_value(
			routine.cumulative
			or profile.item.cumulative
		)

		local rows = {}

		for _, row in ipairs(routine.rows) do
			rows[#rows + 1] = {
				id = index .. ":" .. row.number,

				file = routine.file,
				number = row.number,

				flat = row.flat,
				cumulative = row.cumulative,

				total = total,
				percent = percentage(
					row.cumulative,
					total
				),

				source = row.source,
			}
		end

		vim.list_extend(components, {
			{ type = "space" },

			format.heading(routine.name),

			{
				type = "text",
				text = "  " .. routine.file,
				color = "muted",
			},

			{ type = "space" },

			{
				type = "table",
				id = "routine:" .. index,

				rows = rows,
				columns = columns(),
				row_id = "id",

				sortable = false,
				filterable = false,
				show_status = false,

				on_select = callbacks.jump,
			},

			{ type = "space" },
			{ type = "separator" },
		})
	end

	if #profile.routines == 0 then
		vim.list_extend(components, message(
			"No source lines available."
		))
	end

	return components
end

function M.tab(session, callbacks)
	return {
		id = "source",
		label = "Source",
		navigation = "selectable",

		components = function()
			return M.components(
				session,
				callbacks
			)
		end,

		footer = function()
			return "Tab Switch | Enter Jump"
				.. callbacks.footer()
		end,
	}
end

return M
