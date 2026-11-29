local M = {}

local history = require(
    "go_tools.duplicates.storage.history"
)

local function number(value)
    return tostring(value or 0)
end

local function percent(value)
    return string.format(
        "%.2f%%",
        value or 0
    )
end

local function csv_cell(value)
    local text = tostring(value or "")

    if type(value) == "string"
        and text:match("^[=+%-@\t\r\n]") then

        text = "'" .. text
    end

    if text:find('[,"\r\n]') then
        text = '"'
            .. text:gsub('"', '""')
            .. '"'
    end

    return text
end

local function csv_row(values)
    local result = {}

    for _, value in ipairs(values) do
        table.insert(
            result,
            csv_cell(value)
        )
    end

    return table.concat(result, ",")
end

local function markdown_cell(value)
    local text = tostring(value or "")

    text = text:gsub("\\", "\\\\")
    text = text:gsub("|", "\\|")
    text = text:gsub("[\r\n]", " ")

    return text
end

local function markdown_row(values)
    local result = {}

    for _, value in ipairs(values) do
        table.insert(
            result,
            markdown_cell(value)
        )
    end

    return "| "
        .. table.concat(result, " | ")
        .. " |"
end

function M.json(result)
    local data = {
        version = 1,

        root = result.root or "",
        timestamp = result.timestamp or os.time(),

        git = result.git or {},

        data = history.compact(result),
    }

    return vim.json.encode(data)
end

local function csv_files(stats)
    local lines = {
        csv_row({
            "file",
            "package",
            "total_lines",
            "duplicated_lines",
            "density",
            "total_tokens",
            "duplicated_tokens",
            "token_density",
            "groups",
            "occurrences",
        }),
    }

    for _, file in ipairs(stats.files or {}) do
        table.insert(lines, csv_row({
            file.relative_path or file.path or "",
            file.package or "",

            file.total_lines or 0,
            file.duplicated_lines or 0,
            file.density or 0,

            file.total_tokens or 0,
            file.duplicated_tokens or 0,
            file.token_density or 0,

            file.group_count or 0,
            file.occurrence_count or 0,
        }))
    end

    return lines
end

local function csv_packages(stats)
    local lines = {
        csv_row({
            "package",
            "files",
            "affected_files",
            "total_lines",
            "duplicated_lines",
            "density",
            "total_tokens",
            "duplicated_tokens",
            "token_density",
        }),
    }

    for _, package in ipairs(stats.packages or {}) do
        table.insert(lines, csv_row({
            package.name or "",

            package.files or 0,
            package.affected_files or 0,

            package.total_lines or 0,
            package.duplicated_lines or 0,
            package.density or 0,

            package.total_tokens or 0,
            package.duplicated_tokens or 0,
            package.token_density or 0,
        }))
    end

    return lines
end

local function csv_groups(groups)
    local lines = {
        csv_row({
            "id",
            "kind",
            "occurrences",
            "pairs",
            "min_tokens",
            "max_tokens",
            "min_similarity",
            "max_similarity",
            "average_similarity",
        }),
    }

    for _, group in ipairs(groups) do
        table.insert(lines, csv_row({
            group.id or 0,
            group.kind or "",

            group.occurrence_count or 0,
            group.pair_count or 0,

            group.min_tokens or 0,
            group.max_tokens or 0,

            group.min_similarity or 0,
            group.max_similarity or 0,
            group.average_similarity or 0,
        }))
    end

    return lines
end

local function csv_occurrences(groups)
    local lines = {
        csv_row({
            "group_id",
            "kind",
            "file",
            "start_line",
            "start_column",
            "end_line",
            "end_column_exclusive",
            "lines",
            "tokens",
        }),
    }

    for _, group in ipairs(groups) do
        for _, occurrence in ipairs(
            group.occurrences
        ) do

            table.insert(lines, csv_row({
                group.id or 0,
                group.kind or "",

                occurrence.relative_path
                    or occurrence.path
                    or "",

                occurrence.row + 1,
                occurrence.col + 1,

                occurrence.end_row + 1,
                occurrence.end_col + 1,

                occurrence.line_count,
                occurrence.token_count,
            }))
        end
    end

    return lines
end

function M.csv(result, category)
    category = category or "files"

    local stats = result.statistics
    local groups = result.groups or {}

    local lines

    if category == "files" then
        lines = csv_files(stats)

    elseif category == "packages" then
        lines = csv_packages(stats)

    elseif category == "groups" then
        lines = csv_groups(groups)

    elseif category == "occurrences" then
        lines = csv_occurrences(groups)

    else
        return nil, "Unknown CSV category"
    end

    return table.concat(lines, "\r\n")
        .. "\r\n"
end

function M.markdown(result)
    local stats = result.statistics

    local lines = {
        "# Duplicate Detection Report",
        "",

        "Project: "
            .. markdown_cell(result.root or ""),

        "Generated: "
            .. os.date(
                "%Y-%m-%d %H:%M:%S",
                result.timestamp or os.time()
            ),

        "",
        "## Summary",
        "",

        "| Metric | Value |",
        "|---|---:|",
    }

    local metrics = {
        {"Total files", number(stats.total_files)},
        {"Affected files", number(stats.affected_files)},
        {"Skipped files", number(stats.skipped_files)},

        {"Total lines", number(stats.total_lines)},
        {"Duplicated lines", number(stats.duplicated_lines)},
        {"Duplication density", percent(stats.density)},

        {"Total tokens", number(stats.total_tokens)},
        {"Duplicated tokens", number(stats.duplicated_tokens)},
        {"Token density", percent(stats.token_density)},

        {"Duplicate groups", number(stats.group_count)},
        {"Occurrences", number(stats.occurrence_count)},
        {"Pairs", number(stats.pair_count)},

        {
            "Average similarity",
            percent(
                (stats.average_similarity or 0) * 100
            ),
        },

        {"Exact groups", number(stats.kinds.exact)},
        {"Structural groups", number(stats.kinds.structural)},
        {"Similar groups", number(stats.kinds.similar)},
    }

    for _, metric in ipairs(metrics) do
        table.insert(
            lines,
            markdown_row(metric)
        )
    end

    vim.list_extend(lines, {
        "",
        "## Files",
        "",

        "| File | Lines | Duplicated | Density |",
        "|---|---:|---:|---:|",
    })

    for _, file in ipairs(stats.files or {}) do
        table.insert(lines, markdown_row({
            file.relative_path or file.path,
            number(file.total_lines),
            number(file.duplicated_lines),
            percent(file.density),
        }))
    end

    vim.list_extend(lines, {
        "",
        "## Packages",
        "",

        "| Package | Files | Duplicated | Density |",
        "|---|---:|---:|---:|",
    })

    for _, package in ipairs(stats.packages or {}) do
        table.insert(lines, markdown_row({
            package.name,
            number(package.files),
            number(package.duplicated_lines),
            percent(package.density),
        }))
    end

    vim.list_extend(lines, {
        "",
        "## Duplicate groups",
        "",
    })

    for _, group in ipairs(result.groups or {}) do
        table.insert(lines, string.format(
            "### Group %s - %s",
            tostring(group.id),
            group.kind
        ))

        table.insert(lines, "")

        table.insert(lines, string.format(
            "Occurrences: %d",
            group.occurrence_count
        ))

        table.insert(lines, string.format(
            "Average similarity: %.2f%%",
            group.average_similarity * 100
        ))

        table.insert(lines, "")

        for _, occurrence in ipairs(
            group.occurrences
        ) do

            local last = occurrence.end_row

            if occurrence.end_col == 0
                and last > occurrence.row then
                last = last - 1
            end

            table.insert(lines, string.format(
                "- %s:%d-%d",
                markdown_cell(
                    occurrence.relative_path
                        or occurrence.path
                ),
                occurrence.row + 1,
                last + 1
            ))
        end

        table.insert(lines, "")
    end

    return table.concat(lines, "\n") .. "\n"
end

function M.render(result, format, options)
    options = options or {}

    if format == "json" then
        return M.json(result)

    elseif format == "csv" then
        return M.csv(
            result,
            options.category
        )

    elseif format == "markdown"
        or format == "md" then

        return M.markdown(result)
    end

    return nil, "Unsupported export format"
end

function M.write(result, path, format, options)
    options = options or {}

    if vim.fn.filereadable(path) == 1
        and not options.overwrite then

        return nil, "File already exists"
    end

    local content, err = M.render(
        result,
        format,
        options
    )

    if not content then
        return nil, err
    end

    vim.fn.mkdir(
        vim.fs.dirname(path),
        "p"
    )

    local file, open_error = io.open(
        path,
        "wb"
    )

    if not file then
        return nil, open_error
    end

    local written, write_error =
        file:write(content)

    local closed, close_error = file:close()

    if not written or not closed then
        return nil, write_error or close_error
    end

    return path
end

return M
