local M = {}

local config = require("go_tools.statistics.config")

local function directory(root)
    return vim.fs.joinpath(
        config.get_directory(),
        "history",
        vim.fn.sha256(root)
    )
end

function M.list(root)
    local path = directory(root)

    if vim.fn.isdirectory(path) ~= 1 then
        return {}
    end

    local snapshots = {}

    for name, kind in vim.fs.dir(path) do
        if kind == "file" and name:match("%.json$") then
            local file = vim.fs.joinpath(path, name)
            local data = config.read_json(file)

            if data and data.version == 1
                and data.root == root
                and type(data.totals) == "table" then

                table.insert(snapshots, {
                    id = name,
                    path = file,
                    timestamp = data.timestamp,
                    name = data.snapshot_name,
                    totals = data.totals,
                    git = data.git,
                })
            end
        end
    end

    table.sort(snapshots, function(a, b)
        if a.timestamp == b.timestamp then
            return a.id > b.id
        end

        return a.timestamp > b.timestamp
    end)

    return snapshots
end

function M.load(entry)
    return config.read_json(entry.path)
end

function M.latest(root)
    local snapshots = M.list(root)

    if snapshots[1] then
        return M.load(snapshots[1])
    end

    return nil
end

function M.save(result, name)
    local snapshot = vim.deepcopy(result)

    snapshot.snapshot_name = name
    snapshot.timestamp = os.time()

    local id = os.date("%Y%m%d-%H%M%S")
        .. "-"
        .. tostring(vim.uv.hrtime())
        .. ".json"

    local path = vim.fs.joinpath(
        directory(result.root),
        id
    )

    local ok, err = config.write_json(path, snapshot)

    if not ok then
        return nil, err
    end

    local maximum =
        tonumber(config.get().max_history) or 0

    if maximum > 0 then
        local snapshots = M.list(result.root)

        for i = maximum + 1, #snapshots do
            vim.fn.delete(snapshots[i].path)
        end
    end

    return true
end

function M.delete(entry)
    if vim.fn.delete(entry.path) ~= 0 then
        return nil, "Cannot delete snapshot"
    end

    return true
end

function M.rename(entry, name)
    local data, err = M.load(entry)

    if not data then
        return nil, err
    end

    data.snapshot_name = name

    return config.write_json(entry.path, data)
end

local function csv(value)
    return '"'
        .. tostring(value or ""):gsub('"', '""')
        .. '"'
end

local function markdown(value)
    return tostring(value or "")
        :gsub("|", "\\|")
        :gsub("\n", " ")
end

function M.export(result, format, path)
    local lines = {}

    if format == "JSON" then
        return config.write_json(path, result)

    elseif format == "CSV" then
        table.insert(lines, table.concat({
            "File",
            "Language",
            "Lines",
            "Code",
            "Comments",
            "Blank",
            "Functions",
            "Methods",
            "Complexity",
            "Size",
        }, ","))

        for _, file in ipairs(result.files) do
            local values = {
                file.path,
                file.language,
                file.lines,
                file.code,
                file.comments,
                file.blank,
                file.functions,
                file.methods,
                file.complexity,
                file.size,
            }

            table.insert(lines, table.concat(
                vim.tbl_map(csv, values),
                ","
            ))
        end

    elseif format == "Markdown" then
        lines = {
            "# Project Statistics",
            "",
            "**Project:** " .. markdown(result.root),
            "",
            "| Metric | Value |",
            "|---|---:|",
        }

        local keys = vim.tbl_keys(result.totals)
        table.sort(keys)

        for _, key in ipairs(keys) do
            table.insert(lines, string.format(
                "| %s | %s |",
                markdown(key),
                markdown(result.totals[key])
            ))
        end

        vim.list_extend(lines, {
            "",
            "## Languages",
            "",
            "| Language | Files | Lines | Share |",
            "|---|---:|---:|---:|",
        })

        for _, language in ipairs(result.languages) do
            table.insert(lines, string.format(
                "| %s | %d | %d | %.2f%% |",
                language.name,
                language.files,
                language.lines,
                language.percent
            ))
        end

        vim.list_extend(lines, {
            "",
            "## Files",
            "",
            "| File | Code | Comments | Blank |",
            "|---|---:|---:|---:|",
        })

        for _, file in ipairs(result.files) do
            table.insert(lines, string.format(
                "| %s | %d | %d | %d |",
                markdown(file.path),
                file.code,
                file.comments,
                file.blank
            ))
        end
    else
        return nil, "Unsupported export format"
    end

    local ok, err = pcall(function()
        vim.fn.mkdir(vim.fs.dirname(path), "p")

        if vim.fn.writefile(lines, path) ~= 0 then
            error("Cannot export statistics")
        end
    end)

    if not ok then
        return nil, tostring(err)
    end

    return true
end

return M
