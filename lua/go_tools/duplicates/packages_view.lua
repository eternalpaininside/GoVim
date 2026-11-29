local M = {}

local ui = require("go_tools.duplicates.ui")
local files_view = require("go_tools.duplicates.files_view")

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

function M.select(packages, state, index)
    local result = {}

    index = index or {}

    for _, package in ipairs(packages or {}) do
        if M.matches(
            package,
            state,
            index[package.name]
        ) then
            table.insert(result, package)
        end
    end

    table.sort(result, function(a, b)
        local av = sort_value(a, state.sort)
        local bv = sort_value(b, state.sort)

        if av == bv then
            return a.name < b.name
        end

        if state.descending then
            return av > bv
        end

        return av < bv
    end)

    return result
end

function M.is_expanded(state, package)
    return state.expanded[M.package_id(package)]
        == true
end

function M.toggle(state, package)
    local id = M.package_id(package)

    state.expanded[id] = not state.expanded[id]
end

function M.expand(state, package)
    state.expanded[M.package_id(package)] = true
end

function M.expand_all(state, packages)
    for _, package in ipairs(packages) do
        M.expand(state, package)
    end
end

M.collapse_all = files_view.collapse_all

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
        { M.sort_labels[state.sort], "blue" },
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

local function render_file(document, file)
    local name = vim.fs.basename(
        file.relative_path or file.path
    )

    local prefix = "      "

    local suffix = string.format(
        "  %s / %s lines  ·  %s",
        ui.number(file.duplicated_lines),
        ui.number(file.total_lines),
        ui.percent(file.density)
    )

    local available = document.width
        - ui.width(prefix)
        - ui.width(suffix)

    if available < 8 then
        suffix = "  " .. ui.percent(file.density)

        available = math.max(
            1,
            document.width
                - ui.width(prefix)
                - ui.width(suffix)
        )
    end

    ui.segments(document, {
        { prefix },
        {
            ui.fit(name, available),
            "text",
        },
        {
            suffix,
            ui.density_color(file.density),
        },
    }, {
        kind = "file",
        file = file,
    }, files_view.file_id(file))
end

local function render_details(document, package, files)
    ui.segments(document, {
        { "      Token density: ", "text" },
        {
            ui.percent(package.token_density),
            ui.density_color(package.token_density),
        },
        { "  ·  Tokens: ", "text" },
        {
            ui.number(package.duplicated_tokens)
                .. " / "
                .. ui.number(package.total_tokens),
            "cyan",
        },
    })

    ui.segments(document, {
        { "      Duplicated lines: ", "text" },
        {
            ui.number(package.duplicated_lines)
                .. " / "
                .. ui.number(package.total_lines),
            "cyan",
        },
    })

    ui.add(document, "")

    if #files == 0 then
        ui.add(
            document,
            "      No files",
            "muted"
        )
    else
        local state = files_view.new_state()

        local sorted = files_view.select(
            files,
            state
        )

        for _, file in ipairs(sorted) do
            render_file(document, file)
        end
    end

    ui.add(document, "")
end

local function render_package(
    document,
    package,
    state,
    columns,
    files
)
    local expanded = M.is_expanded(
        state,
        package
    )

    local label = (expanded and "▼ " or "▶ ")
        .. package.name

    columns[5].color = ui.density_color(
        package.density
    )

    ui.table_row(document, columns, {
        label,
        ui.number(package.files),
        ui.number(package.affected_files),
        ui.number(package.duplicated_lines),
        ui.percent(package.density),
    }, {
        kind = "package",
        package = package,
    }, M.package_id(package))

    if expanded then
        render_details(
            document,
            package,
            files
        )
    end
end

function M.render(document, result, state)
    state = state or M.new_state()

    local stats = result.statistics

    local all = stats.packages or {}

    local index = M.index_files(stats.files)

    local packages = M.select(
        all,
        state,
        index
    )

    ui.heading(document, "Package duplication")

    render_controls(document, state)

    ui.add(document, "")

    ui.metric(
        document,
        "Showing packages",
        string.format(
            "%d / %d",
            #packages,
            #all
        ),
        "cyan"
    )

    ui.add(document, "")

    if #packages == 0 then
        ui.empty(document, "No matching packages")
        return
    end

    local columns = ui.columns(document, {
        {
            name = "Package",
            color = "text",
        },
        {
            name = "Files",
            width = 8,
            right = true,
        },
        {
            name = "Affected",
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

    ui.table_header(document, columns)

    for _, package in ipairs(packages) do
        render_package(
            document,
            package,
            state,
            columns,
            index[package.name] or {}
        )
    end
end

return M
