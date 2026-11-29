local M = {}

local ui = require("go_tools.duplicates.ui")

M.filters = {
    "all",
    "affected",
    "clean",
}

M.sorts = {
    "name",
    "density",
    "token_density",
    "lines",
    "duplicated",
    "tokens",
    "groups",
    "occurrences",
}

M.sort_labels = {
    name = "File name",
    density = "Line density",
    token_density = "Token density",
    lines = "Total lines",
    duplicated = "Duplicated lines",
    tokens = "Duplicated tokens",
    groups = "Duplicate groups",
    occurrences = "Occurrences",
}

function M.new_state()
    return {
        filter = "all",
        search = "",
        sort = "density",
        descending = true,
        expanded = {},
    }
end

function M.file_id(file)
    return "file:" .. file.path
end

function M.matches(file, state)
    local affected = file.occurrence_count > 0

    if state.filter == "affected"
        and not affected then
        return false
    end

    if state.filter == "clean"
        and affected then
        return false
    end

    local query = string.lower(state.search or "")

    if query == "" then
        return true
    end

    local path = string.lower(
        file.relative_path or file.path
    )

    return path:find(query, 1, true) ~= nil
end

local function sort_value(file, sort)
    if sort == "name" then
        return file.relative_path or file.path
    elseif sort == "lines" then
        return file.total_lines
    elseif sort == "duplicated" then
        return file.duplicated_lines
    elseif sort == "tokens" then
        return file.duplicated_tokens
    elseif sort == "groups" then
        return file.group_count
    elseif sort == "occurrences" then
        return file.occurrence_count
    elseif sort == "token_density" then
        return file.token_density
    end

    return file.density
end

function M.select(files, state)
    local result = {}

    for _, file in ipairs(files or {}) do
        if M.matches(file, state) then
            table.insert(result, file)
        end
    end

    table.sort(result, function(a, b)
        local av = sort_value(a, state.sort)
        local bv = sort_value(b, state.sort)

        if av == bv then
            return a.path < b.path
        end

        if state.descending then
            return av > bv
        end

        return av < bv
    end)

    return result
end

function M.is_expanded(state, file)
    return state.expanded[M.file_id(file)] == true
end

function M.toggle(state, file)
    local id = M.file_id(file)

    state.expanded[id] = not state.expanded[id]
end

function M.expand(state, file)
    state.expanded[M.file_id(file)] = true
end

function M.expand_all(state, files)
    for _, file in ipairs(files) do
        M.expand(state, file)
    end
end

function M.collapse_all(state)
    state.expanded = {}
end

function M.index_occurrences(groups)
    local result = {}

    for _, group in ipairs(groups or {}) do
        for index, occurrence in ipairs(
            group.occurrences
        ) do
            local path = occurrence.path

            if not result[path] then
                result[path] = {}
            end

            table.insert(result[path], {
                group = group,
                occurrence = occurrence,
                index = index,
            })
        end
    end

    for _, entries in pairs(result) do
        table.sort(entries, function(a, b)
            local left = a.occurrence
            local right = b.occurrence

            if left.row ~= right.row then
                return left.row < right.row
            end

            if left.col ~= right.col then
                return left.col < right.col
            end

            if a.group.id ~= b.group.id then
                return a.group.id < b.group.id
            end

            return a.index < b.index
        end)
    end

    return result
end

local function render_controls(document, state)
    local segments = {
        { "  Filter: ", "text" },
    }

    local labels = {
        all = "All",
        affected = "Affected",
        clean = "Clean",
    }

    for _, filter in ipairs(M.filters) do
        table.insert(segments, {
            " " .. labels[filter] .. " ",
            state.filter == filter
                and "active"
                or "muted",
        })
    end

    ui.segments(document, segments)

    ui.segments(document, {
        { "  Sort: ", "text" },
        {
            M.sort_labels[state.sort],
            "blue",
        },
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

local function render_occurrence(document, entry)
    local group = entry.group
    local occurrence = entry.occurrence

    local first, last =
        ui.occurrence_lines(occurrence)

    local label = string.format(
        "      #%03d %s",
        group.id,
        ui.kind_label(group.kind)
    )

    local location = string.format(
        " · %d-%d",
        first,
        last
    )

    local details = string.format(
        " · %s tokens · %s avg.",
        ui.number(occurrence.token_count),
        ui.similarity(group.average_similarity)
    )

    local available = document.width
        - ui.width(label)
        - ui.width(location)

    if available < ui.width(details) then
        details = ""
    end

    ui.segments(document, {
        {
            label,
            ui.kind_color(group.kind),
        },
        {
            location,
            "text",
        },
        {
            details,
            "muted",
        },
    }, {
        kind = "occurrence",
        group = group,
        occurrence = occurrence,
        index = entry.index,
    }, ui.occurrence_id(group, occurrence))
end

local function render_details(document, file, entries)
    ui.segments(document, {
        { "      Token density: ", "muted" },
        {
            ui.percent(file.token_density),
            ui.density_color(file.token_density),
        },
        { "  ·  Tokens: ", "muted" },
        {
            ui.number(file.duplicated_tokens)
                .. " / "
                .. ui.number(file.total_tokens),
            "cyan",
        },
    })

    ui.segments(document, {
        { "      Groups: ", "muted" },
        {
            ui.number(file.group_count),
            "blue",
        },
        { "  ·  Occurrences: ", "muted" },
        {
            ui.number(file.occurrence_count),
            "purple",
        },
    })

    if #entries == 0 then
        ui.add(
            document,
            "      No duplicate occurrences",
            "green"
        )
    else
        ui.add(document, "")

        for _, entry in ipairs(entries) do
            render_occurrence(document, entry)
        end
    end

    ui.add(document, "")
end

local function render_file(
    document,
    file,
    state,
    columns,
    entries
)
    local expanded = M.is_expanded(state, file)

    local label = (expanded and "▼ " or "▶ ")
        .. (file.relative_path or file.path)

    columns[4].color = ui.density_color(
        file.density
    )

    ui.table_row(document, columns, {
        label,
        ui.number(file.total_lines),
        ui.number(file.duplicated_lines),
        ui.percent(file.density),
    }, {
        kind = "file",
        file = file,
    }, M.file_id(file))

    if expanded then
        render_details(document, file, entries)
    end
end

function M.render(document, result, state)
    state = state or M.new_state()

    local all = result.statistics.files or {}
    local files = M.select(all, state)

    ui.heading(document, "File duplication")

    render_controls(document, state)

    ui.add(document, "")

    ui.metric(
        document,
        "Showing files",
        string.format("%d / %d", #files, #all),
        "cyan"
    )

    ui.add(document, "")

    if #files == 0 then
        ui.empty(document, "No matching files")
        return
    end

    local columns = ui.columns(document, {
        {
            name = "File",
            color = "text",
        },
        {
            name = "Lines",
            width = 10,
            right = true,
        },
        {
            name = "Duplicated",
            width = 12,
            right = true,
        },
        {
            name = "Density",
            width = 10,
            right = true,
        },
    })

    if not columns then
        ui.empty(document, "Window is too narrow")
        return
    end

    local occurrences = M.index_occurrences(
        result.groups
    )

    ui.table_header(document, columns)

    for _, file in ipairs(files) do
        render_file(
            document,
            file,
            state,
            columns,
            occurrences[file.path] or {}
        )
    end
end

return M
