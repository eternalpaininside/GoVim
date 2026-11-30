local M = {}
local list = require("core.ui.list")

local ui = require("go_tools.duplicates.ui")
local files_view = require("go_tools.duplicates.ui.files")

M.filters = files_view.filters

M.sorts = {
    "name",
    "density",
    "token_density",
    "files",
    "affected",
    "lines",
    "duplicated",
    "tokens",
}

M.sort_labels = {
    name = "Package name",
    density = "Line density",
    token_density = "Token density",
    files = "Total files",
    affected = "Affected files",
    lines = "Total lines",
    duplicated = "Duplicated lines",
    tokens = "Duplicated tokens",
}

M.new_state = files_view.new_state

function M.package_id(package)
    return "package:" .. package.name
end

function M.index_files(files)
    local result = {}

    for _, file in ipairs(files or {}) do
        local name = file.package

        if not name then
            name = vim.fs.dirname(
                file.relative_path or file.path
            ) or "."
        end

        if not result[name] then
            result[name] = {}
        end

        table.insert(result[name], file)
    end

    return result
end

function M.matches(package, state, files)
    local affected = package.affected_files > 0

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

    if string.lower(package.name):find(
        query, 1, true
    ) then
        return true
    end

    for _, file in ipairs(files or {}) do
        local path = string.lower(
            file.relative_path or file.path
        )

        if path:find(query, 1, true) then
            return true
        end
    end

    return false
end

local function sort_value(package, sort)
    if sort == "name" then
        return package.name

    elseif sort == "files" then
        return package.files

    elseif sort == "affected" then
        return package.affected_files

    elseif sort == "lines" then
        return package.total_lines

    elseif sort == "duplicated" then
        return package.duplicated_lines

    elseif sort == "tokens" then
        return package.duplicated_tokens

    elseif sort == "token_density" then
        return package.token_density
    end

    return package.density
end

function M.select(rows, state, index)
    return list.select(rows, state, {
        matches = function(row) return M.matches(row, state, (index or {})[row.name]) end,
        value = sort_value,
        tie = function(a, b) return a.name < b.name end,
    })
end

for method, callback in pairs(list.expansion(M.package_id)) do M[method] = callback end

local function file_segments(file, width)
    local prefix = "      "
    local suffix = string.format("  %s / %s lines  ·  %s", ui.number(file.duplicated_lines), ui.number(file.total_lines), ui.percent(file.density))
    local available = width - ui.width(prefix) - ui.width(suffix)
    if available < 8 then
        suffix = "  " .. ui.percent(file.density)
        available = math.max(1, width - ui.width(prefix) - ui.width(suffix))
    end
    return { { prefix }, { ui.fit(vim.fs.basename(file.relative_path or file.path), available), "text" }, { suffix, ui.density_color(file.density) } }
end
local function details(package, files)
    return {
        { type = "segments", items = {
            { "      Token density: ", "text" }, { ui.percent(package.token_density), ui.density_color(package.token_density) },
            { "  ·  Tokens: ", "text" }, { ui.number(package.duplicated_tokens) .. " / " .. ui.number(package.total_tokens), "cyan" },
        } },
        { type = "segments", items = { { "      Duplicated lines: ", "text" }, { ui.number(package.duplicated_lines) .. " / " .. ui.number(package.total_lines), "cyan" } } },
        { type = "space" },
        { type = "text", text = "      No files", color = "muted", visible = #files == 0 },
        { type = "entries", items = files_view.select(files, files_view.new_state()),
            segments = function(file, _, _, _, document) return file_segments(file, document.width) end,
            action = function(file) return { kind = "file", file = file } end, row_id = files_view.file_id },
        { type = "space" },
    }
end

function M.components(result, state)
    state = state or M.new_state()
    local all = result.statistics.packages or {}
    local index = M.index_files(result.statistics.files)
    local packages = M.select(all, state, index)
    return { { type = "collection", title = "Package duplication", label = "Showing packages", empty = "No matching packages",
        state = state, rows = packages, total = #all, filters = M.filters, labels = { all = "All", affected = "Affected", clean = "Clean" }, sort_labels = M.sort_labels,
        table = { type = "table", id = "duplicate-packages", controls = false, qualified_ids = false,
        rows = packages, row_id = M.package_id,
        is_expanded = function(package) return M.is_expanded(state, package) end,
        columns = {
            { key = "name", label = "Package", flex = 1, value = function(package)
                return (M.is_expanded(state, package) and "▼ " or "▶ ") .. package.name
            end },
            { key = "files", label = "Files", width = 8, align = "right", format = "number" },
            { key = "affected_files", label = "Affected", width = 10, align = "right", format = "number" },
            { key = "duplicated_lines", label = "Duplicated", width = 12, align = "right", format = "number" },
            { key = "density", label = "Density", width = 10, align = "right", format = ui.percent, color = ui.density_color },
        },
        row_actions = function(package) return { kind = "package", package = package } end,
        details = function(package) return details(package, index[package.name] or {}) end,
 },
    } }
end

function M.render(document, result, state)
    require("core.ui").compose(document, M.components(result, state), state)
end

return M
