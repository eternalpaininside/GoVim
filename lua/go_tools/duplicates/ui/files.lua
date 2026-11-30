local M = {}
local list = require("core.ui.list")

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
    return list.state("density")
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

function M.select(rows, state)
    return list.select(rows, state, {
        matches = function(row) return M.matches(row, state) end,
        value = sort_value,
        tie = function(a, b) return a.path < b.path end,
    })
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

for method, callback in pairs(list.expansion(M.file_id)) do M[method] = callback end

local function occurrence_segments(entry, width)
    local group, occurrence = entry.group, entry.occurrence
    local first, last = ui.occurrence_lines(occurrence)
    local label = string.format("      #%03d %s", group.id, ui.kind_label(group.kind))
    local location = string.format(" · %d-%d", first, last)
    local details = string.format(" · %s tokens · %s avg.", ui.number(occurrence.token_count), ui.similarity(group.average_similarity))
    if width - ui.width(label) - ui.width(location) < ui.width(details) then details = "" end
    return { { label, ui.kind_color(group.kind) }, { location, "text" }, { details, "muted" } }
end
local function details(file, entries)
    return {
        { type = "segments", items = {
            { "      Token density: ", "muted" }, { ui.percent(file.token_density), ui.density_color(file.token_density) },
            { "  ·  Tokens: ", "muted" }, { ui.number(file.duplicated_tokens) .. " / " .. ui.number(file.total_tokens), "cyan" },
        } },
        { type = "segments", items = { { "      Groups: ", "muted" }, { ui.number(file.group_count), "blue" },
            { "  ·  Occurrences: ", "muted" }, { ui.number(file.occurrence_count), "purple" } } },
        { type = "text", text = "      No duplicate occurrences", color = "green", visible = #entries == 0 },
        { type = "space", visible = #entries > 0 },
        { type = "entries", items = entries,
            segments = function(entry, _, _, _, document) return occurrence_segments(entry, document.width) end,
            action = function(entry) return { kind = "occurrence", group = entry.group, occurrence = entry.occurrence, index = entry.index } end,
            row_id = function(entry) return ui.occurrence_id(entry.group, entry.occurrence) end },
        { type = "space" },
    }
end

function M.components(result, state)
    state = state or M.new_state()
    local all = result.statistics.files or {}
    local files = M.select(all, state)
    local occurrences = M.index_occurrences(result.groups)
    return { { type = "collection", title = "File duplication", label = "Showing files", empty = "No matching files",
        state = state, rows = files, total = #all, filters = M.filters, labels = { all = "All", affected = "Affected", clean = "Clean" }, sort_labels = M.sort_labels,
        table = { type = "table", id = "duplicate-files", controls = false, qualified_ids = false,
        rows = files, row_id = M.file_id,
        is_expanded = function(file) return M.is_expanded(state, file) end,
        columns = {
            { key = "name", label = "File", flex = 1, value = function(file)
                return (M.is_expanded(state, file) and "▼ " or "▶ ") .. (file.relative_path or file.path)
            end },
            { key = "total_lines", label = "Lines", width = 10, align = "right", format = "number" },
            { key = "duplicated_lines", label = "Duplicated", width = 12, align = "right", format = "number" },
            { key = "density", label = "Density", width = 10, align = "right", format = ui.percent, color = ui.density_color },
        },
        row_actions = function(file) return { kind = "file", file = file } end,
        details = function(file) return details(file, occurrences[file.path] or {}) end,
 },
    } }
end

function M.render(document, result, state)
    require("core.ui").compose(document, M.components(result, state), state)
end

return M
