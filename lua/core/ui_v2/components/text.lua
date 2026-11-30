local M = {}

function M.text(document, component)
    document:add(
        component.text or "",
        {
            color = component.color,
            id = component.id,
            data = component.data,
            selectable = component.selectable,
            component = component,
        }
    )
end

function M.heading(document, component)
    document:heading(component.text or "")
end

function M.space(document, component)
    document:space(component.count or 1)
end

function M.separator(document)
    document:separator()
end

function M.segments(document, component)
    document:segments(
        component.items or {},
        {
            id = component.id,
            data = component.data,
            selectable = component.selectable,
            component = component,
        }
    )
end

return M
