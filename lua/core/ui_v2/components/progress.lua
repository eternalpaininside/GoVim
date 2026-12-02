local document = require("core.ui_v2.document")

local M = {}

local function resolve(value, screen)
	if type(value) == "function" then
		return value(screen.state, screen)
	end

	return value
end

local function number(value)
	value = tonumber(value) or 0

	if value ~= value
		or value == math.huge
		or value == -math.huge
	then
		return 0
	end

	return value
end

function M.bar(value, maximum, width)
	local ratio = maximum > 0
		and value / maximum
		or 0

	ratio = math.max(
		0,
		math.min(1, ratio)
	)

	local filled = math.floor(
		ratio * width + 0.5
	)

	return string.rep("━", filled),
		string.rep("─", width - filled)
end

local function render_row(
	doc,
	label,
	value,
	maximum,
	color,
	label_width,
	formatted
)
	local value_width = math.min(
		12,
		math.max(1, doc.width - label_width - 8)
	)

	local bar_width = math.max(
		1,
		doc.width - label_width - value_width - 8
	)

	local filled, empty = M.bar(
		value,
		maximum,
		bar_width
	)

	doc:segments({
		{ text = "  " },
		{
			text = document.fit(
				label,
				label_width
			),
			color = "text",
		},
		{ text = "  " },
		{
			text = filled,
			color = color or "green",
		},
		{
			text = empty,
			color = "separator",
		},
		{ text = "  " },
		{
			text = document.fit(
				formatted,
				value_width,
				"right"
			),
			color = color or "cyan",
		},
	})
end

function M.progress(doc, component, screen)
	local value = number(
		resolve(component.value, screen)
	)

	local maximum = number(
		resolve(component.maximum, screen) or 100
	)

	local label = resolve(
		component.label,
		screen
	) or ""

	local color = component.color

	if type(color) == "function" then
		color = color(value, maximum)
	end

	local percent = maximum > 0
		and value / maximum * 100
		or 0

	local formatted = component.format
		and component.format(value, maximum)
		or string.format("%.1f%%", percent)

	if doc.width < 16 then
		doc:add(
			document.fit(formatted, doc.width),
			{ color = color or "cyan" }
		)

		return
	end

	render_row(
		doc,
		label,
		value,
		maximum,
		color,
		math.max(
			1,
			math.min(
				component.label_width or 18,
				math.floor(doc.width * 0.3)
			)
		),
		formatted
	)
end

local function render_stacked(doc, component, items, total)
	if total <= 0 then
		doc:add("  No data", {
			color = "muted",
		})

		return
	end

	local width = math.max(1, doc.width - 4)

	local segments = {
		{ text = "  " },
	}

	local cumulative = 0
	local previous = 0

	for _, item in ipairs(items) do
		local value = math.max(0, number(item.value))

		cumulative = cumulative + value

		local position = math.floor(
			cumulative / total * width + 0.5
		)

		position = math.min(width, position)

		local length = math.max(
			0,
			position - previous
		)

		if length > 0 then
			segments[#segments + 1] = {
				text = string.rep(" ", length),
				color = "bg_" .. (item.color or "cyan"),
			}
		end

		previous = position
	end

	doc:segments(segments)
	doc:space(1)

	local columns = math.max(
		1,
		math.min(
			component.legend_columns or 4,
			math.floor((doc.width - 4) / 28)
		)
	)

	local gap = 4

	local cell_width = math.floor(
		(doc.width - 4 - gap * (columns - 1))
		/ columns
	)

	local legend = {
		{ text = "  " },
	}

	for index, item in ipairs(items) do
		local value = math.max(0, number(item.value))
		local percent = value / total * 100

		local formatted = component.format
			and component.format(value, percent, item)
			or string.format("%.1f%%", percent)

		local value_width = vim.fn.strdisplaywidth(formatted)

		local label_width = math.max(
			1,
			cell_width - value_width - 3
		)

		legend[#legend + 1] = {
			text = "■ ",
			color = item.color or "cyan",
		}

		legend[#legend + 1] = {
			text = document.fit(item.label, label_width),
			color = "text",
		}

		legend[#legend + 1] = {
			text = " " .. formatted,
			color = item.color or "cyan",
		}

		if index % columns == 0 or index == #items then
			doc:segments(legend)

			legend = {
				{ text = "  " },
			}
		else
			legend[#legend + 1] = {
				text = string.rep(" ", gap),
			}
		end
	end
end


function M.distribution(doc, component, screen)
	local items = resolve(
		component.items,
		screen
	) or {}

	if component.title then
		doc:heading(component.title)
	end

	local total = 0

	for _, item in ipairs(items) do
		total = total + math.max(
			0,
			number(item.value)
		)
	end

	if component.mode == "stacked" then
		render_stacked(doc, component, items, total)
		return
	end

	for _, item in ipairs(items) do
		local value = math.max(
			0,
			number(item.value)
		)

		local percent = total > 0
			and value / total * 100
			or 0

		local formatted = component.format
			and component.format(
				value,
				percent,
				item
			)
			or string.format("%.1f%%", percent)

		if doc.width < 16 then
			doc:add(
				document.fit(
					tostring(item.label)
					.. " "
					.. formatted,
					doc.width
				),
				{ color = item.color or "cyan" }
			)
		else
			render_row(
				doc,
				item.label,
				value,
				total,
				item.color or "cyan",
				math.max(
					1,
					math.min(
						component.label_width or 18,
						math.floor(doc.width * 0.3)
					)
				),
				formatted
			)
		end
	end
end

return M
