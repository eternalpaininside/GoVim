local M = {}
function M.open(options)
    local selected = 1
    for index, item in ipairs(options.items) do if item.key == options.current then selected = index end end
    local function move(screen, direction)
        selected = math.max(1, math.min(#options.items, selected + direction))
        screen:render()
        screen:select("option:" .. selected)
    end
    local screen = require("core.ui").open({
        title = options.title, filetype = "govim-choice",
        components = {
            { type = "heading", text = options.title },
            { type = "group", items = function()
                local items = {}
                for index, item in ipairs(options.items) do
                    local active = index == selected
                    items[#items + 1] = { type = "segments", id = "option:" .. index,
                        items = { { active and "  ▸ " or "    ", active and "cyan" or "muted" },
                            { item.label, active and "active" or "title" },
                            { item.key == options.current and "  ✓" or "", "green" } } }
                    items[#items + 1] = { type = "text", text = "      " .. (item.description or ""), color = "muted" }
                    items[#items + 1] = { type = "space" }
                end
                return items
            end },
        },
        footer = "j/k Navigate · Enter Select · q Cancel",
        actions = {
            j = function(s) move(s, 1) end, k = function(s) move(s, -1) end,
            ["<Down>"] = function(s) move(s, 1) end, ["<Up>"] = function(s) move(s, -1) end,
            ["<CR>"] = function(s)
                local id = s:selected_id()
                local item = options.items[tonumber((id or ""):match("^option:(%d+)$")) or selected]
                if item then s:close(); options.on_select(item.key) end
            end,
        },
    })
    screen:select("option:" .. selected)
    return screen
end
return M
