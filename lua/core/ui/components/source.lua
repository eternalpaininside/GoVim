local M = {}
local ui = require("core.ui.functional")

local function syntax(document, ranges, language)
    local lines = {}
    for index, range in ipairs(ranges) do lines[index] = range.source end
    local text = table.concat(lines, "\n")
    local ok, parser = pcall(vim.treesitter.get_string_parser, text, language)
    if not ok then return end
    local query = vim.treesitter.query.get(language, "highlights")
    if not query then return end
    local trees = parser:parse()
    if not trees or not trees[1] then return end
    for id, node in query:iter_captures(trees[1]:root(), text, 0, -1) do
        local sr, sc, er, ec = node:range()
        for index = sr, math.min(er, #ranges - 1) do
            local range = ranges[index + 1]
            local first, last = index == sr and sc or 0, index == er and ec or #range.source
            if last > first then document.marks[#document.marks + 1] = {
                row = range.row, start_col = range.start_col + first, end_col = range.start_col + last,
                group = "@" .. query.captures[id] .. "." .. language, priority = 110,
            } end
        end
    end
end

function M.render(document, component, screen)
    local groups = type(component.items) == "function" and component.items(screen.state, screen) or component.items
    local ranges = {}
    local function add(text, group)
        local line = "  " .. (text or "")
        ui.add(document, line)
        if group and #line > 2 then document.marks[#document.marks + 1] = { row = #document.lines - 1, start_col = 2, end_col = #line, group = group } end
    end
    local function separator() add(string.rep("─", math.max(1, document.width - 2)), component.border) end
    for _, group in ipairs(groups or {}) do
        add(); add(group[component.title or "name"], component.title_color)
        add(group[component.subtitle or "file"], component.subtitle_color); add(); separator()
        local labels = {}
        for _, column in ipairs(component.columns) do
            labels[#labels + 1] = column.width and string.format("%" .. column.width .. "s", column.label) or column.label
        end
        add(table.concat(labels, "  "), component.subtitle_color); separator()
        for _, row in ipairs(group[component.rows or "rows"] or {}) do
            local text, spans = "  ", {}
            for index, column in ipairs(component.columns) do
                if index > 1 then text = text .. "  " end
                local first = #text
                local value = tostring(row[column.key] or "")
                text = text .. (column.width and string.format("%" .. column.width .. "s", value) or value)
                local color = type(column.color) == "function" and column.color(value, row, group) or column.color
                if color then spans[#spans + 1] = { start_col = first, end_col = #text, group = color } end
                if column.syntax then ranges[#ranges + 1] = { row = #document.lines, start_col = first, source = value } end
            end
            local location = { file = group[component.subtitle or "file"], number = row[component.line or "number"] }
            ui.add(document, text, nil, function(current)
                local source = component.source and component.source(location, screen.state, current)
                require("core.ui.source").open(source, current)
            end, location.file .. ":" .. location.number)
            for _, span in ipairs(spans) do span.row = #document.lines - 1; document.marks[#document.marks + 1] = span end
            local heat = component.heat and component.heat(row, group)
            if heat then document.marks[#document.marks + 1] = {
                row = #document.lines - 1, start_col = 0, end_row = #document.lines, end_col = 0,
                group = heat, hl_eol = true, hl_mode = "combine", priority = 200,
            } end
        end
        separator()
    end
    if component.language then syntax(document, ranges, component.language) end
end

return M
