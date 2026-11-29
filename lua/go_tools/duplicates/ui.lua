local base = require("go_tools.statistics.ui")

local M = setmetatable({}, {
    __index = base,
})

M.kinds = {
    exact = {
        label = "Exact",
        color = "green",
        icon = "=",
    },

    structural = {
        label = "Structural",
        color = "blue",
        icon = "~",
    },

    similar = {
        label = "Similar",
        color = "yellow",
        icon = "≈",
    },
}

M.tabs = {
    { id = "overview", label = "Overview" },
    { id = "groups", label = "Groups" },
    { id = "files", label = "Files" },
    { id = "packages", label = "Packages" },
    { id = "history", label = "History" },
}

function M.kind_label(kind)
    local item = M.kinds[kind]

    return item and item.label or "Unknown"
end

function M.kind_color(kind)
    local item = M.kinds[kind]

    return item and item.color or "muted"
end

function M.kind_icon(kind)
    local item = M.kinds[kind]

    return item and item.icon or "?"
end

function M.percent(value)
    if value == nil then
        return "N/A"
    end

    return string.format("%.2f%%", value)
end

function M.similarity(value)
    if value == nil then
        return "N/A"
    end

    return M.percent(value * 100)
end

function M.density_color(value)
    value = value or 0

    if value >= 20 then
        return "red"
    elseif value >= 10 then
        return "yellow"
    elseif value >= 5 then
        return "blue"
    end

    return "green"
end

function M.similarity_color(value)
    if value == nil then
        return "muted"
    elseif value >= 0.95 then
        return "green"
    elseif value >= 0.85 then
        return "cyan"
    elseif value >= 0.7 then
        return "yellow"
    end

    return "muted"
end

function M.density_change_color(value)
    if value > 0 then
        return "red"
    elseif value < 0 then
        return "green"
    end

    return "muted"
end

function M.occurrence_lines(occurrence)
    local first = occurrence.row
    local last = occurrence.end_row

    if occurrence.end_col == 0
        and last > first then

        last = last - 1
    end

    return first + 1, last + 1
end

function M.occurrence_path(occurrence)
    return occurrence.relative_path
        or occurrence.path
        or "Unknown"
end

function M.location(occurrence)
    local first, last =
        M.occurrence_lines(occurrence)

    local path = M.occurrence_path(occurrence)

    if first == last then
        return string.format(
            "%s:%d",
            path,
            first
        )
    end

    return string.format(
        "%s:%d-%d",
        path,
        first,
        last
    )
end

function M.group_id(group)
    return "group:" .. tostring(group.id)
end

function M.occurrence_id(group, occurrence)
    return "occurrence:" .. vim.json.encode({
        group.id,
        occurrence.path or occurrence.relative_path,
        occurrence.row,
        occurrence.col,
        occurrence.end_row,
        occurrence.end_col,
    })
end

function M.empty(document, message)
    M.add(document, "")
    M.add(
        document,
        "  " .. (message or "No results"),
        "muted"
    )
    M.add(document, "")
end

function M.tab_index(id)
    for index, tab in ipairs(M.tabs) do
        if tab.id == id then
            return index
        end
    end

    return 1
end

function M.tab_id(index)
    return M.tabs[index]
        and M.tabs[index].id
        or M.tabs[1].id
end

function M.next_tab(current, direction)
    direction = direction or 1

    local index = M.tab_index(current)

    index = (index - 1 + direction)
        % #M.tabs + 1

    return M.tab_id(index)
end

function M.tab_bar(document, active)
    local segments = {}
    local used = 0

    for index, tab in ipairs(M.tabs) do
        local label = string.format(
            " %d %s ",
            index,
            tab.label
        )

        local width = M.width(label)

        if used > 0
            and used + width > document.width then

            M.segments(document, segments)

            segments = {}
            used = 0
        end

        if width > document.width then
            label = M.fit(label, document.width)
            width = M.width(label)
        end

        table.insert(segments, {
            label,
            tab.id == active
                and "active"
                or "muted",
        })

        used = used + width
    end

    if #segments > 0 then
        M.segments(document, segments)
    end

    M.separator(document)
end

function M.metric(document, label, value, color)
    label = tostring(label)
    value = tostring(value)

    local value_width = math.min(
        M.width(value),
        math.max(1, document.width - 4)
    )

    local label_width = math.max(
        0,
        document.width - value_width - 4
    )

    M.segments(document, {
        { "  " },
        { M.fit(label, label_width), "text" },
        { "  " },
        {
            M.fit(value, value_width, true),
            color or "text",
        },
    })
end

function M.distribution(document, kinds)
    kinds = kinds or {}

    local items = {
        {
            name = "Exact",
            value = kinds.exact or 0,
            color = "green",
        },

        {
            name = "Structural",
            value = kinds.structural or 0,
            color = "blue",
        },

        {
            name = "Similar",
            value = kinds.similar or 0,
            color = "yellow",
        },
    }

    local total = 0

    for _, item in ipairs(items) do
        total = total + item.value
    end

    if total == 0 then
        M.empty(document, "No duplicate groups")
        return
    end

    M.add(document, "")
    M.stacked_bar(document, items)
    M.add(document, "")

    for _, item in ipairs(items) do
        local percentage =
            item.value / total * 100

        local value = string.format(
            "%s (%s)",
            M.number(item.value),
            M.percent(percentage)
        )

        M.metric(
            document,
            item.name,
            value,
            item.color
        )
    end
end

function M.density_bar(document, label, value)
    value = value or 0

    local color = M.density_color(value)

    M.metric(
        document,
        label,
        M.percent(value),
        color
    )

    local width = math.max(
        1,
        document.width - 4
    )

    M.segments(document, {
        { "  " },
        { M.bar(value, 100, width), color },
    })
end

function M.columns(document, definitions)
    local columns = {}
    local available = document.width - 2

    available = available
        - math.max(0, #definitions - 1) * 2

    if available < #definitions then
        return nil
    end

    local remaining = available
    local flexible = {}

    for index, definition in ipairs(definitions) do
        local column = vim.deepcopy(definition)

        columns[index] = column

        if column.width then
            column.width = math.max(
                1,
                column.width
            )

            remaining = remaining - column.width
        else
            table.insert(flexible, index)
        end
    end

    -- Уменьшаем фиксированные столбцы,
    -- если окно слишком узкое.
    while remaining < #flexible do
        local widest

        for _, column in ipairs(columns) do
            if column.width
                and column.width > 1
                and (
                    not widest
                    or column.width > widest.width
                ) then

                widest = column
            end
        end

        if not widest then
            break
        end

        widest.width = widest.width - 1
        remaining = remaining + 1
    end

    if #flexible > 0 then
        local width = math.floor(
            remaining / #flexible
        )

        local extra = remaining % #flexible

        for position, index in ipairs(flexible) do
            columns[index].width = math.max(
                1,
                width + (position <= extra and 1 or 0)
            )
        end
    end

    return columns
end

function M.window(title, filetype)
    return base.window(
        title or " Duplicate Detection ",
        filetype or "go_duplicates"
    )
end

function M.table_header(document, columns)
    local adjusted = vim.deepcopy(columns)

    adjusted[1].name = "  " .. adjusted[1].name
    adjusted[1].width = adjusted[1].width + 2

    base.table_header(document, adjusted)
end

function M.table_row(document, columns, values, action, id)
    local adjusted = vim.deepcopy(columns)
    local row = vim.deepcopy(values)

    adjusted[1].width = adjusted[1].width + 2
    row[1] = "  " .. tostring(row[1])

    base.table_row(
        document,
        adjusted,
        row,
        action,
        id
    )
end

return M
