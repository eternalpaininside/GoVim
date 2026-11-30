local document = require("core.ui_v2.document")

local M = {}

local function resolve(value, screen)
	if type(value) == "function" then
		return value(screen.state, screen)
	end

	return value
end

local function render_group(
	doc,
	items,
	first,
	last,
	screen
)
	local count = last - first + 1
	local gap = 2

	local available =
		doc.width - 4 - gap * (count - 1)

	local width = math.floor(
		available / count
	)

	local remainder = available % count

	local top = { { text = "  " } }
	local labels = { { text = "  " } }
	local values = { { text = "  " } }
	local descriptions = { { text = "  " } }
	local bottom = { { text = "  " } }

	local function append(
		segments,
		text,
		color
	)
		segments[#segments + 1] = {
			text = text,
			color = color,
		}
	end

	local function content(
		segments,
		text,
		color,
		size
	)
		append(segments, "│ ", "separator")

		append(
			segments,
			document.fit(text, size - 4),
			color
		)

		append(segments, " │", "separator")
	end

	for index = first, last do
		local item = items[index]

		local size = width

		if index - first < remainder then
			size = size + 1
		end

		append(
			top,
			"╭" .. string.rep("─", size - 2) .. "╮",
			"separator"
		)

		content(
			labels,
			resolve(item.label, screen) or "",
			"muted",
			size
		)

		local value = resolve(
			item.value,
			screen
		)

		if item.format then
			value = item.format(value, item)
		end

		local color = item.color

		if type(color) == "function" then
			color = color(value, item)
		end

		content(
			values,
			value,
			color or "cyan",
			size
		)

		content(
			descriptions,
			resolve(item.description, screen) or "",
			item.description_color or "muted",
			size
		)

		append(
			bottom,
			"╰" .. string.rep("─", size - 2) .. "╯",
			"separator"
		)

		if index < last then
			for _, segments in ipairs({
				top,
				labels,
				values,
				descriptions,
				bottom,
			}) do
				append(
					segments,
					string.rep(" ", gap)
				)
			end
		end
	end

	doc:segments(top)
	doc:segments(labels)
	doc:segments(values)
	doc:segments(descriptions)
	doc:segments(bottom)
end

function M.render(doc, component, screen)
	local items = resolve(
		component.items,
		screen
	) or {}

	if #items == 0 then
		return
	end

	if component.title then
		doc:heading(component.title)
	end

	local min_width = math.max(
		12,
		component.min_width or 22
	)

	local max_columns = math.max(
		1,
		math.floor(component.columns or 4)
	)

	local columns = math.max(
		1,
		math.min(
			max_columns,
			math.floor(
				(doc.width - 2) / (min_width + 2)
			)
		)
	)

	if doc.width < 12 then
		for _, item in ipairs(items) do
			doc:add(
				document.fit(
					resolve(item.label, screen),
					doc.width
				),
				{ color = "muted" }
			)

			doc:add(
				document.fit(
					resolve(item.value, screen),
					doc.width
				),
				{ color = "cyan" }
			)
		end

		return
	end

	for first = 1, #items, columns do
		if first > 1 then
			doc:space()
		end

		render_group(
			doc,
			items,
			first,
			math.min(
				#items,
				first + columns - 1
			),
			screen
		)
	end
end

return M
