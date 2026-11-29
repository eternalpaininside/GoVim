local M = {}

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
    return {
        filter = "all",
        search = "",
        sort = "size",
        descending = true,
        expanded = {},
    }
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

function M.select(groups, state)
    local result = {}

    for _, group in ipairs(groups or {}) do
        if M.matches(group, state) then
            table.insert(result, group)
        end
    end

    table.sort(result, function(a, b)
        local av = sort_value(a, state.sort)
        local bv = sort_value(b, state.sort)

        if av == bv then
            return a.id < b.id
        end

        if state.descending then
            return av > bv
        end

        return av < bv
    end)

    return result
end

function M.toggle(state, group)
    local id = ui.group_id(group)

    state.expanded[id] =
        not state.expanded[id]
end

function M.expand(state, group)
    state.expanded[ui.group_id(group)] = true
end

function M.expand_all(state, groups)
    for _, group in ipairs(groups) do
        M.expand(state, group)
    end
end

function M.collapse_all(state)
    state.expanded = {}
end

function M.is_expanded(state, group)
    return state.expanded[ui.group_id(group)]
        == true
end

local function render_controls(document, state)
    local segments = {
        { "  Filter: ", "text" },
    }

    for _, filter in ipairs(M.filters) do
        local label = filter == "all"
            and "All"
            or ui.kind_label(filter)

        table.insert(segments, {
            " " .. label .. " ",
            state.filter == filter
                and "active"
                or "muted",
        })
    end

    ui.segments(document, segments)

    ui.segments(document, {
        { "  Sort: ", "text" },
        { state.sort, "blue" },
        {
            state.descending and " ↓" or " ↑",
            "cyan",
        },
    })

    if state.search ~= "" then
        ui.segments(document, {
            { "  Search: ", "text" },
            { state.search, "cyan" },
        })
    end
end

local function render_occurrence(
    document,
    group,
    occurrence,
    index
)
    local location = ui.location(occurrence)

    local prefix = string.format(
        "      %02d  ",
        index
    )

    local suffix = string.format(
        "  %s lines · %s tokens",
        ui.number(occurrence.line_count),
        ui.number(occurrence.token_count)
    )

    local available = document.width
        - ui.width(prefix)
        - ui.width(suffix)

    if available < 12 then
        suffix = ""

        available = math.max(
            1,
            document.width - ui.width(prefix)
        )
    end

    ui.segments(document, {
        { prefix, "muted" },
        {
            ui.fit(location, available),
            "text",
        },
        { suffix, "muted" },
    }, {
        kind = "occurrence",
        group = group,
        occurrence = occurrence,
        index = index,
    }, ui.occurrence_id(group, occurrence))
end

local function render_group(
    document,
    group,
    state,
    columns
)
    local expanded = M.is_expanded(
        state,
        group
    )

    local arrow = expanded and "▼" or "▶"

    local label = string.format(
        "%s #%03d %s",
        arrow,
        group.id,
        ui.kind_label(group.kind)
    )

    columns[1].color = ui.kind_color(
        group.kind
    )

    columns[4].color = ui.similarity_color(
        group.average_similarity
    )

    ui.table_row(document, columns, {
        label,
        ui.number(group.max_tokens),
        ui.number(group.occurrence_count),
        ui.similarity(group.average_similarity),
    }, {
        kind = "group",
        group = group,
    }, ui.group_id(group))

    if not expanded then
        return
    end

    for index, occurrence in ipairs(
        group.occurrences
    ) do
        render_occurrence(
            document,
            group,
            occurrence,
            index
        )
    end

    ui.add(document, "")
end

function M.render(document, result, state)
    state = state or M.new_state()

    local groups = M.select(
        result.groups,
        state
    )

    ui.heading(document, "Duplicate groups")

    render_controls(document, state)

    ui.add(document, "")

    ui.metric(
        document,
        "Showing groups",
        string.format(
            "%d / %d",
            #groups,
            #(result.groups or {})
        ),
        "cyan"
    )

    ui.add(document, "")

    if #groups == 0 then
        ui.empty(
            document,
            "No matching duplicate groups"
        )

        return
    end

    local columns = ui.columns(document, {
        {
            name = "Group",
        },
        {
            name = "Tokens",
            width = 10,
            right = true,
        },
        {
            name = "Occurrences",
            width = 12,
            right = true,
        },
        {
            name = "Similarity",
            width = 12,
            right = true,
        },
    })

    if not columns then
        ui.empty(
            document,
            "Window is too narrow"
        )

        return
    end

    ui.table_header(document, columns)

    for _, group in ipairs(groups) do
        render_group(
            document,
            group,
            state,
            columns
        )
    end
end

return M
