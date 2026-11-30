local M = {}

function M.state(sort)
    return { filter = "all", search = "", sort = sort, descending = true, expanded = {} }
end

-- Domain modules provide matching, sort values and the tie-breaker. The input
-- array and its rows are never modified.
function M.select(source, state, options)
    local rows = {}
    for _, row in ipairs(source or {}) do
        if not options.matches or options.matches(row) then rows[#rows + 1] = row end
    end
    table.sort(rows, function(a, b)
        local av, bv = options.value(a, state.sort), options.value(b, state.sort)
        if av == bv then return options.tie(a, b) end
        if state.descending then return av > bv end
        return av < bv
    end)
    return rows
end

function M.expansion(id)
    local methods = {}
    function methods.is_expanded(state, row) return state.expanded[id(row)] == true end
    function methods.toggle(state, row)
        local key = id(row)
        state.expanded[key] = not state.expanded[key]
    end
    function methods.expand(state, row) state.expanded[id(row)] = true end
    function methods.expand_all(state, rows)
        for _, row in ipairs(rows) do methods.expand(state, row) end
    end
    function methods.collapse_all(state) state.expanded = {} end
    return methods
end

function M.controls(document, state, filters, labels, sorts)
    local ui = require("core.ui.functional")
    local segments = { { "  Filter: ", "text" } }
    for _, filter in ipairs(filters) do
        local label
        if type(labels) == "function" then label = labels(filter) else label = labels[filter] or filter end
        segments[#segments + 1] = { " " .. label .. " ", state.filter == filter and "active" or "muted" }
    end
    ui.segments(document, segments)
    local sort = state.sort
    if sorts then sort = sorts[state.sort] end
    ui.segments(document, {
        { "  Sort: ", "text" }, { sort, "blue" },
        { state.descending and " ↓" or " ↑", "cyan" },
    })
    if state.search ~= "" then
        ui.segments(document, { { "  Search: ", "text" }, { state.search, "cyan" } })
    end
end

return M
