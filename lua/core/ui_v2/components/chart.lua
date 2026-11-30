local document = require("core.ui_v2.document")

local M = {}

local function resolve(value, screen)
	if type(value) == "function" then
		return value(screen.state, screen)
	end

	return value
end

local function normalize(points)
	local result = {}

	for index, point in ipairs(points) do
		if type(point) == "number" then
			point = {
				value = point,
				label = tostring(index),
			}
		end

		local value = tonumber(point.value)

		if value
			and value == value
			and value ~= math.huge
			and value ~= -math.huge
		then
			result[#result + 1] = {
				value = value,
				label = tostring(
					point.label or index
				),
			}
		end
	end

	return result
end

local function bounds(points, component)
	local minimum = points[1].value
	local maximum = minimum

	for _, point in ipairs(points) do
		minimum = math.min(
			minimum,
			point.value
		)

		maximum = math.max(
			maximum,
			point.value
		)
	end

	minimum = component.min or minimum
	maximum = component.max or maximum

	if maximum <= minimum then
		maximum = minimum + 1
	end

	return minimum, maximum
end

local function create_grid(width, height)
	local grid = {}

	for y = 1, height do
		grid[y] = {}

		for x = 1, width do
			grid[y][x] = " "
		end
	end

	return grid
end

local function put(grid, x, y, char)
	if grid[y] and grid[y][x] then
		grid[y][x] = char
	end
end

local function draw_line(
	grid,
	x1,
	y1,
	x2,
	y2
)
	local dx = math.abs(x2 - x1)
	local dy = -math.abs(y2 - y1)

	local sx = x1 < x2 and 1 or -1
	local sy = y1 < y2 and 1 or -1

	local err = dx + dy

	while true do
		if grid[y1][x1] ~= "●" then
			put(grid, x1, y1, "·")
		end

		if x1 == x2 and y1 == y2 then
			break
		end

		local e2 = 2 * err

		if e2 >= dy then
			err = err + dy
			x1 = x1 + sx
		end

		if e2 <= dx then
			err = err + dx
			y1 = y1 + sy
		end
	end
end

function M.render(doc, component, screen)
	local points = normalize(
		resolve(component.points, screen) or {}
	)

	if component.title then
		doc:heading(component.title)
	end

	if #points == 0 then
		doc:add(
			"  No chart data",
			{ color = "muted" }
		)

		return
	end

	local format = component.format
		or function(value)
			return string.format("%.1f", value)
		end

	if doc.width < 20 then
		doc:add(
			document.fit(
				format(points[#points].value),
				doc.width
			),
			{ color = component.color or "cyan" }
		)

		return
	end

	local minimum, maximum = bounds(
		points,
		component
	)

	local height = math.max(
		3,
		math.floor(component.height or 10)
	)

	local label_width = math.min(
		14,
		math.max(
			6,
			document.width(format(minimum)),
			document.width(format(maximum))
		)
	)

	local width = math.max(
		1,
		doc.width - label_width - 6
	)

	local grid = create_grid(width, height)
	local coordinates = {}

	for index, point in ipairs(points) do
		local x = #points == 1
			and math.floor((width + 1) / 2)
			or math.floor(
				(index - 1)
				/ (#points - 1)
				* (width - 1)
				+ 0.5
			) + 1

		local ratio = (
			point.value - minimum
		) / (maximum - minimum)

		ratio = math.max(
			0,
			math.min(1, ratio)
		)

		local y = height - math.floor(
			ratio * (height - 1) + 0.5
		)

		coordinates[#coordinates + 1] = {
			x = x,
			y = y,
		}
	end

	for index = 2, #coordinates do
		local a = coordinates[index - 1]
		local b = coordinates[index]

		draw_line(
			grid,
			a.x,
			a.y,
			b.x,
			b.y
		)
	end

	for _, point in ipairs(coordinates) do
		put(grid, point.x, point.y, "●")
	end

	for y = 1, height do
		local value = maximum
			- (y - 1)
			/ (height - 1)
			* (maximum - minimum)

		local label = ""

		if y == 1
			or y == height
			or y == math.ceil(height / 2)
		then
			label = format(value)
		end

		doc:segments({
			{ text = "  " },
			{
				text = document.fit(
					label,
					label_width,
					"right"
				),
				color = "muted",
			},
			{
				text = " │ ",
				color = "separator",
			},
			{
				text = table.concat(grid[y]),
				color = component.color or "cyan",
			},
		})
	end

	doc:segments({
		{
			text = string.rep(
				" ",
				label_width + 3
			),
		},
		{
			text = "└"
				.. string.rep("─", width + 1),
			color = "separator",
		},
	})

	local first = points[1].label
	local last = points[#points].label

	local first_width = math.floor(width / 2)

	doc:segments({
		{
			text = string.rep(
				" ",
				label_width + 5
			),
		},
		{
			text = document.fit(
				first,
				first_width
			),
			color = "muted",
		},
		{
			text = document.fit(
				#points > 1 and last or "",
				width - first_width,
				"right"
			),
			color = "muted",
		},
	})

	if component.summary ~= false then
		doc:space()

		doc:segments({
			{
				text = "  First: ",
				color = "muted",
			},
			{
				text = format(points[1].value),
				color = "text",
			},
			{
				text = "    Latest: ",
				color = "muted",
			},
			{
				text = format(points[#points].value),
				color = component.color or "cyan",
			},
			{
				text = "    Points: ",
				color = "muted",
			},
			{
				text = tostring(#points),
				color = "text",
			},
		})
	end
end

return M
