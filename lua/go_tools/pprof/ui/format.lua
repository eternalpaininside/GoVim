local M = {}

local document = require("core.ui_v2.document")

function M.percent(value)
	return string.format("%.2f%%", value or 0)
end

function M.function_name(value)
	return value:match("([^/]+)$") or value
end

function M.color(value)
	if value >= 30 then
		return "red"
	elseif value >= 10 then
		return "yellow"
	end

	return "green"
end

function M.heading(text)
	return {
		type = "heading",
		text = text,
	}
end

function M.metric(label, value, color)
	return {
		type = "segments",
		id = "metric:" .. label,
		selectable = true,

		items = {
			{
				text = "  "
					.. document.fit(label, 14)
					.. " : ",
				color = "muted",
			},
			{
				text = tostring(value or "N/A"),
				color = color or "text",
			},
		},
	}
end

function M.columns()
	return {
		{
			key = "name",
			label = "FUNCTION",
			flex = 1,
			format = M.function_name,

			color = function(_, row)
				return row.runtime
					and "muted"
					or "text"
			end,
		},
		{
			key = "flat",
			label = "SELF",
			width = 13,
			align = "right",
			sortable = false,
		},
		{
			key = "flat_percent",
			label = "SELF %",
			width = 12,
			align = "right",
			format = M.percent,
			color = M.color,
		},
		{
			key = "cumulative",
			label = "TOTAL",
			width = 13,
			align = "right",
			sortable = false,
		},
		{
			key = "cumulative_percent",
			label = "TOTAL %",
			width = 12,
			align = "right",
			format = M.percent,
			color = M.color,
		},
	}
end

return M
