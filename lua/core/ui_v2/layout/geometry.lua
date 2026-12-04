local M = {}

function M.inset(rect, padding)
	padding = padding or {}

	local top = padding.top or 0
	local bottom = padding.bottom or 0
	local left = padding.left or 0
	local right = padding.right or 0

	return {
		row = rect.row + top,
		col = rect.col + left,

		width = math.max(
			0,
			rect.width - left - right
		),

		height = math.max(
			0,
			rect.height - top - bottom
		),
	}
end

function M.split(rect, options)
	options = options or {}

	local direction =
		options.direction or "horizontal"

	local ratio = options.ratio or 0.5
	local gap = options.gap or 1

	assert(
		direction == "horizontal"
		or direction == "vertical",
		"Invalid layout direction"
	)

	assert(
		ratio > 0 and ratio < 1,
		"Layout ratio must be between 0 and 1"
	)

	assert(
		gap >= 0 and gap % 1 == 0,
		"Invalid layout gap"
	)

	local horizontal =
		direction == "horizontal"

	local size = horizontal
		and rect.width or rect.height

	local available = size - gap

	if available < 2 then
		return nil, "Not enough space for layout"
	end

	local first = math.max(
		1,
		math.min(
			available - 1,
			math.floor(available * ratio)
		)
	)

	local second = available - first

	if horizontal then
		return {
			{
				row = rect.row,
				col = rect.col,
				width = first,
				height = rect.height,
			},
			{
				row = rect.row,
				col = rect.col + first + gap,
				width = second,
				height = rect.height,
			},
		}
	end

	return {
		{
			row = rect.row,
			col = rect.col,
			width = rect.width,
			height = first,
		},
		{
			row = rect.row + first + gap,
			col = rect.col,
			width = rect.width,
			height = second,
		},
	}
end

return M
