local highlight = require("core.ui_v2.highlight")

local M = {}

local function apply_highlights(
	document, lines, marks, start_row, offsets
)
	for _, mark in ipairs(marks) do
		for row = mark.start_row, mark.end_row do
			local line = lines[row + 1]

			if line then
				local first = row == mark.start_row
					and mark.start_col or 0

				local last = row == mark.end_row
					and mark.end_col or #line

				local offset = offsets[row + 1]

				document:highlight_group(
					start_row + row,
					offset + first,
					offset + last,
					mark.group,
					mark.priority
				)
			end
		end
	end
end

function M.render(document, component)
	local source = component.text or ""
	local language = component.language or "go"

	local lines = vim.split(source, "\n", {
		plain = true,
	})

	local start_row = #document.lines + 1
	local start_line = component.start_line or 1

	local number_width = #tostring(
		start_line + #lines - 1
	)

	local padding = string.rep(
		" ",
		component.padding or 2
	)

	local offsets = {}

	for index, line in ipairs(lines) do
		local prefix = padding

		if component.line_numbers then
			local number = start_line + index - 1

			prefix = prefix
				.. string.format(
					"%" .. number_width .. "d",
					number
				)
				.. " │ "
		end

		offsets[index] = #prefix

		local row = document:add(prefix .. line, {
			selectable = component.selectable == true,
		})

		if component.line_numbers then
			document:highlight(
				row,
				#padding,
				#prefix,
				"muted"
			)
		end
	end

	if component.highlight == false then
		return
	end

	local marks = highlight.parse(source, language)

	apply_highlights(
		document,
		lines,
		marks,
		start_row,
		offsets
	)
end

return M
