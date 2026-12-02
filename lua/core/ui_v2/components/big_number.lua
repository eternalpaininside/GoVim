local M = {}

local glyphs = {
	["0"] = { "┏━┓", "┃ ┃", "┗━┛" },
	["1"] = { " ╻ ", " ┃ ", " ╹ " },
	["2"] = { "╺━┓", "┏━┛", "┗━╸" },
	["3"] = { "╺━┓", "╺━┫", "╺━┛" },
	["4"] = { "╻ ╻", "┗━┫", "  ╹" },
	["5"] = { "┏━╸", "┗━┓", "╺━┛" },
	["6"] = { "┏━╸", "┣━┓", "┗━┛" },
	["7"] = { "╺━┓", "  ┃", "  ╹" },
	["8"] = { "┏━┓", "┣━┫", "┗━┛" },
	["9"] = { "┏━┓", "┗━┫", "╺━┛" },

	["."] = { " ", " ", "•" },
	[","] = { " ", " ", "╵" },
	["-"] = { "   ", "━━━", "   " },
	["+"] = { " ╻ ", "━╋━", " ╹ " },
	["%"] = { "● ╱", " ╱ ", "╱ ●" },
	[" "] = { " ", " ", " " },

	["p"] = { "┏━┓", "┣━┛", "╹  " },
	["s"] = { "┏━╸", "┗━┓", "╺━┛" },
	["m"] = { "┏┳┓", "┃┃┃", "╹ ╹" },
	["n"] = { "┏━┓", "┃ ┃", "╹ ╹" },
	["u"] = { "╻ ╻", "┃ ┃", "┗━┛" },
	["B"] = { "┏━┓", "┣━┫", "┗━┛" },
	["k"] = { "╻ ╱", "┣┫ ", "╹ ╲" },
	["K"] = { "╻ ╱", "┣┫ ", "╹ ╲" },
	["M"] = { "┏┳┓", "┃┃┃", "╹ ╹" },
	["G"] = { "┏━╸", "┃ ┓", "┗━┛" },
	["T"] = { "━┳━", " ┃ ", " ╹ " },
	["i"] = { " ● ", " ┃ ", " ╹ " },
	["µ"] = { "╻ ╻", "┣━┛", "╹  " },
	["/"] = { "  ╱", " ╱ ", "╱  " },
}

function M.render(value)
	local text = tostring(value or "")
	local lines = { "", "", "" }

	if text == "" then
		return nil
	end

	for index = 1, vim.fn.strchars(text) do
		local char = vim.fn.strcharpart(
			text,
			index - 1,
			1
		)
		local glyph = glyphs[char]

		if not glyph then
			return nil
		end

		for row = 1, 3 do
			if index > 1 then
				lines[row] = lines[row] .. " "
			end

			lines[row] = lines[row] .. glyph[row]
		end
	end

	return lines
end

function M.width(lines)
	if not lines then
		return 0
	end

	local width = 0

	for _, line in ipairs(lines) do
		width = math.max(
			width,
			vim.fn.strdisplaywidth(line)
		)
	end

	return width
end

return M
