local ui = require("core.ui.functional")
local table_component = require("core.ui.components.table")

local M = {}
local components = {}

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
        resolve(component.color, screen)
    )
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

components.table = table_component.render

function M.bind(items, screen)
    items = resolve(items, screen) or {}

    for _, component in ipairs(items) do
        if component.type == "table" then
            table_component.bind(component, screen)
        end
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

            render(document, component, screen)
        end
    end
end

return M
