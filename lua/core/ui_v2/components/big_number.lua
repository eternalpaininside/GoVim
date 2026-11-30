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
}

function M.render(value)
    local text = tostring(value or "")
    local lines = { "", "", "" }

    if text == "" then
        return nil
    end

    for index = 1, #text do
        local char = text:sub(index, index)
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
