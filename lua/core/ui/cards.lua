local M = {}

local function content(ui, card, inner, kind)
    if kind == "big" then
        local digits = ui.big_number(card[2])
        for _, line in ipairs(digits) do
            if ui.width(line) > inner then digits = { "", ui.fit(ui.number(card[2]), inner), "" }; break end
        end
        return {
            { card[1], "title" }, { "", "text" },
            { ui.center(digits[1], inner), card[3] or "cyan" },
            { ui.center(digits[2], inner), card[3] or "cyan" },
            { ui.center(digits[3], inner), card[3] or "cyan" }, { "", "text" },
        }
    elseif kind == "comparison" then
        local before, after = card[2], card[3]
        local delta = after - before
        local color = ui.change_color(delta)
        return {
            { card[1], "title" }, { ui.delta(delta), color },
            { ui.number(before) .. " → " .. ui.number(after), "text" },
            { ui.signed_percent(ui.change_percent(before, after)), color },
        }
    end
    return { { card[1], "muted" }, { ui.number(card[2]), card[3] or "cyan" } }
end

-- All card variants share sizing, frames, gutters and text fitting. Only their
-- content rows and responsive breakpoints differ.
function M.render(ui, document, cards, kind)
    local wide = kind == "small" and 90 or 100
    local medium = kind == "small" and 54 or kind == "big" and 64 or 60
    local columns = document.width >= wide and 3 or document.width >= medium and 2 or 1
    local width = math.max(4, math.floor((document.width - 2 * (columns - 1)) / columns))
    local inner = width - 4
    for first = 1, #cards, columns do
        local rows = {}
        for index = first, math.min(#cards, first + columns - 1) do
            local body = content(ui, cards[index], inner, kind)
            for row = 1, #body + 2 do
                rows[row] = rows[row] or {}
                local segments = rows[row]
                if index > first then segments[#segments + 1] = { "  " } end
                if row == 1 or row == #body + 2 then
                    segments[#segments + 1] = { (row == 1 and "┌" or "└") .. string.rep("─", width - 2) .. (row == 1 and "┐" or "┘"), "border" }
                else
                    local value = body[row - 1]
                    segments[#segments + 1] = { "│ ", "border" }
                    segments[#segments + 1] = { ui.fit(value[1], inner), value[2] }
                    segments[#segments + 1] = { " │", "border" }
                end
            end
        end
        for _, row in ipairs(rows) do ui.segments(document, row) end
    end
end
return M
