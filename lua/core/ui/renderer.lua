local ui = require("core.ui.functional")
local table_component = require("core.ui.components.table")

local M = {}
local components = {}
components.source = require("core.ui.components.source").render

local function resolve(value, screen)
    if type(value) == "function" then
        return value(screen.state, screen)
    end

    return value
end

components.text = function(document, component, screen)
    ui.add(
        document,
        tostring(resolve(component.text, screen) or ""),
        component.highlight and nil or resolve(component.color, screen), component.action, component.id
    )
    if component.highlight and #document.lines[#document.lines] > 0 then
        document.marks[#document.marks + 1] = { row = #document.lines - 1, start_col = 0,
            end_col = #document.lines[#document.lines], group = component.highlight }
    end
end

components.breadcrumb = function(document, component, screen)
    ui.add(document, "  " .. require("core.ui.explorer").breadcrumb(screen.state, screen.options and screen.options.tree), component.color)
end

components.heading = function(document, component, screen)
    ui.heading(
        document,
        resolve(component.text, screen) or ""
    )
end

components.separator = function(document)
    ui.separator(document)
end

components.space = function(document, component)
    for _ = 1, component.lines or 1 do
        ui.add(document, "")
    end
end

components.metrics = function(document, component, screen)
    for _, item in ipairs(resolve(component.items, screen) or {}) do
        ui.metric(document, item[1], item[2], item[3])
    end
end

components.empty = function(document, component, screen)
    ui.add(document, "")
    ui.add(document, "  " .. (resolve(component.text, screen) or "No results"), "muted")
    ui.add(document, "")
end

components.cards = function(document, component, screen)
    ui.cards(
        document,
        resolve(component.items, screen) or {}
    )
end

components.chart = function(document, component, screen)
    ui.chart(
        document,
        resolve(component.data, screen) or {},
        component.height or 10
    )
end

components.custom = function(document, component, screen)
    component.render(document, screen.state, screen)
end

components.group = function(document, component, screen)
    M.render(document, component.items, screen)
end

components.segments = function(document, component, screen)
    ui.segments(document, resolve(component.items, screen) or {}, component.action, component.id)
end

components.tabs = function(document, component, screen)
    ui.tab_bar(document, resolve(component.items, screen) or {},
        screen.state[component.key or "tab"], component)
end

components.lines = function(document, component, screen)
    for _, line in ipairs(resolve(component.items, screen) or {}) do
        local text = (component.padding or "") .. line
        ui.add(document, text, component.highlight and nil or component.color)
        if component.highlight and #text > 0 then document.marks[#document.marks + 1] = {
            row = #document.lines - 1, start_col = #(component.padding or ""), end_col = #text, group = component.highlight,
        } end
    end
end

components.collection = function(document, component, screen)
    local rows = resolve(component.rows, screen) or {}
    ui.heading(document, component.title)
    require("core.ui.list").controls(document, component.state, component.filters, component.labels, component.sort_labels)
    ui.add(document, "")
    ui.metric(document, component.label, string.format("%d / %d", #rows, component.total), "cyan")
    ui.add(document, "")
    if #rows == 0 then components.empty(document, { text = component.empty }, screen)
    else
        M.render(document, { vim.tbl_extend("force", {}, component.table, { rows = rows }) }, screen)
    end
end

components.entries = function(document, component, screen)
    for index, row in ipairs(resolve(component.items, screen) or {}) do
        ui.segments(document, component.segments(row, index, screen.state, screen, document),
            component.action and component.action(row, screen.state, screen, index),
            component.row_id and component.row_id(row, index))
    end
end

components.progress = function(document, component, screen)
    local value = resolve(component.value, screen) or 0
    local width = math.max(1, math.min(resolve(component.width, screen) or 50, document.width - (component.margin or 6)))
    ui.segments(document, {
        { component.label and ("  " .. component.label .. "  ") or "  ", component.padding_color ~= false and "muted" or nil },
        { ui.bar(value, component.maximum or 100, width, component.filled, component.empty),
            resolve(component.color, screen) or "green" },
        { component.format and component.format(value) or "", "text" },
    })
end

for _, name in ipairs({ "big_cards", "comparison_cards", "stacked_bar" }) do
    local render = ui[name]
    components[name] = function(document, component, screen)
        render(document, resolve(component.items, screen) or {})
    end
end

components.paired_bar = function(document, component, screen)
    ui.paired_bar(document, resolve(component.label, screen),
        resolve(component.before, screen), resolve(component.after, screen))
end

components.panels = function(document, component, screen)
    local panels = resolve(component.items, screen) or {}
    local width = math.max(4, math.floor((document.width - 2 * (#panels - 1)) / math.max(1, #panels)))
    local rows = 0
    for _, panel in ipairs(panels) do rows = math.max(rows, #(panel.lines or {})) end
    for row = 0, rows + 1 do
        local segments = {}
        for index, panel in ipairs(panels) do
            if index > 1 then segments[#segments + 1] = { "  " } end
            local color = panel.color or "border"
            if row == 0 or row == rows + 1 then
                segments[#segments + 1] = { (row == 0 and "┌" or "└") .. string.rep("─", width - 2) .. (row == 0 and "┐" or "┘"), color }
            else
                local value = panel.lines[row] or ""
                local text = type(value) == "table" and value[1] or value
                local group = type(value) == "table" and value[2] or "text"
                segments[#segments + 1] = { "│ ", color }
                segments[#segments + 1] = { ui.fit(text, width - 4), group }
                segments[#segments + 1] = { " │", color }
            end
        end
        ui.segments(document, segments)
    end
end

components.table = function(document, component, screen)
    table_component.render(document, component, screen)
end

-- Bind each visible component to a proxy. Shared keys are dispatched to the
-- table under the cursor, so a second table never shadows the first one.
function M.bind(items, screen)
    local bindings = {}
    local function visit(list)
        for _, component in ipairs(resolve(list, screen) or {}) do
            if resolve(component.visible, screen) ~= false then
                if component.type == "group" then visit(component.items) end
                if component.type == "table" then
                    local proxy = setmetatable({ map = function(_, key, callback)
                        bindings[key] = bindings[key] or {}
                        table.insert(bindings[key], { component = component, callback = callback })
                    end }, { __index = screen, __newindex = function(_, key, value) screen[key] = value end })
                    table_component.bind(table_component.resolve(component, screen), proxy)
                elseif component.type == "tabs" then
                    ui.bind_tabs(function(key, callback) screen:map(key, callback) end,
                        resolve(component.items, screen), function()
                            return screen.state[component.key or "tab"]
                        end, function(tab)
                            local change = component.on_change or screen.options.on_tab
                            if change then change(tab, screen)
                            else screen:set(component.key or "tab", tab) end
                        end)
                end
            end
        end
    end
    -- Rendered components are the source of truth: hidden and replaced
    -- components must not leave mappings behind. Nested/custom presenters
    -- register through M.render as well.
    visit((screen.document or {}).bindings or items)
    for key, candidates in pairs(bindings) do
        screen:map(key, function()
            local id = screen:selected_id()
            for _, binding in ipairs(candidates) do
                local prefix = binding.component.id .. ":"
                if type(id) == "string" and id:sub(1, #prefix) == prefix then
                    binding.callback(screen)
                    return
                end
            end
            if #candidates == 1 then candidates[1].callback(screen) end
        end)
    end
end

function M.register(name, render)
    assert(type(name) == "string")
    assert(type(render) == "function")

    components[name] = render
end

function M.render(document, items, screen)
    items = resolve(items, screen) or {}

    for _, component in ipairs(items) do
        local visible = resolve(
            component.visible,
            screen
        )

        if visible ~= false then
            local render = components[component.type]

            if not render then
                error(
                    "Unknown UI component: "
                    .. tostring(component.type)
                )
            end

            if component.type == "table" or component.type == "tabs" then
                document.bindings = document.bindings or {}
                document.bindings[#document.bindings + 1] = component
            end
            render(document, component, screen)
        end
    end
end

return M
