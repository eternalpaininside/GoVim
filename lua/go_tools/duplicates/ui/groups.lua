local M = {}
local list = require("core.ui.list")

local ui = require("go_tools.duplicates.ui")

M.filters = {
    "all",
    "exact",
    "structural",
    "similar",
}

M.sorts = {
    "size",
    "occurrences",
    "similarity",
    "type",
}

local kind_order = {
    exact = 1,
    structural = 2,
    similar = 3,
}

function M.new_state()
    return list.state("size")
end
function M.matches(group, state)
    if state.filter ~= "all"
        and group.kind ~= state.filter then

        return false
    end

    local query = string.lower(state.search or "")

    if query == "" then
        return true
    end

    for _, occurrence in ipairs(group.occurrences) do
        local path = string.lower(
            ui.occurrence_path(occurrence)
        )

        if path:find(query, 1, true) then
            return true
        end
    end

    return false
end

local function sort_value(group, sort)
    if sort == "occurrences" then
        return group.occurrence_count

    elseif sort == "similarity" then
        return group.average_similarity

    elseif sort == "type" then
        return kind_order[group.kind] or 0
    end

    return group.max_tokens
end

function M.select(rows, state)
    return list.select(rows, state, {
        matches = function(row) return M.matches(row, state) end,
        value = sort_value,
        tie = function(a, b) return a.id < b.id end,
    })
end
for method, callback in pairs(list.expansion(ui.group_id)) do M[method] = callback end

local function occurrence_segments(occurrence, index, width)
    local prefix = string.format("      %02d  ", index)
    local suffix = string.format("  %s lines · %s tokens", ui.number(occurrence.line_count), ui.number(occurrence.token_count))
    local available = width - ui.width(prefix) - ui.width(suffix)
    if available < 12 then suffix = ""; available = math.max(1, width - ui.width(prefix)) end
    return { { prefix, "muted" }, { ui.fit(ui.location(occurrence), available), "text" }, { suffix, "muted" } }
end

function M.components(result, state)
    state = state or M.new_state()
    local all = result.groups or {}
    local groups = M.select(all, state)
    return { { type = "collection", title = "Duplicate groups", label = "Showing groups", empty = "No matching duplicate groups",
        state = state, rows = groups, total = #all, filters = M.filters, labels = function(value) return value == "all" and "All" or ui.kind_label(value) end, sort_labels = M.sort_labels,
        table = { type = "table", id = "duplicate-groups", controls = false, qualified_ids = false,
        rows = groups, row_id = ui.group_id,
        is_expanded = function(group) return M.is_expanded(state, group) end,
        columns = {
            { key = "name", label = "Group", flex = 1,
                value = function(group) return string.format("%s #%03d %s", M.is_expanded(state, group) and "▼" or "▶", group.id, ui.kind_label(group.kind)) end,
                color = function(_, group) return ui.kind_color(group.kind) end },
            { key = "max_tokens", label = "Tokens", width = 10, align = "right", format = "number" },
            { key = "occurrence_count", label = "Occurrences", width = 12, align = "right", format = "number" },
            { key = "average_similarity", label = "Similarity", width = 12, align = "right", format = ui.similarity, color = ui.similarity_color },
        },
        row_actions = function(group) return { kind = "group", group = group } end,
        details = function(group) return {
            { type = "entries", items = group.occurrences,
                segments = function(occurrence, index, _, _, document) return occurrence_segments(occurrence, index, document.width) end,
                action = function(occurrence, _, _, index) return { kind = "occurrence", group = group, occurrence = occurrence, index = index } end,
                row_id = function(occurrence) return ui.occurrence_id(group, occurrence) end },
            { type = "space" },
        } end,
 },
    } }
end

function M.render(document, result, state)
    require("core.ui").compose(document, M.components(result, state), state)
end

return M
