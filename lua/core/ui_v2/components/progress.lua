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
