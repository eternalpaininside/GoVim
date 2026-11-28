
local M = {}

local function new_stats()
    return {
        statements = 0,
        covered = 0,
        uncovered = 0,
        percent = 0,
    }
end

local function update_stats(stats, block)
    stats.statements = stats.statements + block.statements

    if block.count > 0 then
        stats.covered = stats.covered + block.statements
    else
        stats.uncovered = stats.uncovered + block.statements
    end
end

local function finalize_stats(stats)
    if stats.statements == 0 then
        stats.percent = 0
        return
    end

    stats.percent = stats.covered / stats.statements * 100
end

local function parse_block(line)
    local file, sl, sc, el, ec, statements, count =
        line:match(
            "^(.+):(%d+)%.(%d+),(%d+)%.(%d+)%s+(%d+)%s+(%d+)$"
        )

    if not file then
        return nil
    end

    return {
        file = file,

        start_line = tonumber(sl),
        start_col = tonumber(sc),

        end_line = tonumber(el),
        end_col = tonumber(ec),

        statements = tonumber(statements),
        count = tonumber(count),
    }
end

function M.parse(path)
    if vim.fn.filereadable(path) ~= 1 then
        return nil, "Coverage profile not found"
    end

    local ok, lines = pcall(vim.fn.readfile, path)

    if not ok then
        return nil, "Cannot read coverage profile"
    end

    local mode = (lines[1] or ""):match("^mode:%s+(%S+)$")

    if mode ~= "set"
        and mode ~= "count"
        and mode ~= "atomic"
    then
        return nil, "Invalid coverage mode"
    end

    local result = {
        mode = mode,
        files = {},
        packages = {},
        stats = new_stats(),
    }

    local seen = {}

    for i = 2, #lines do
        if lines[i] ~= "" then
            local block = parse_block(lines[i])

            if not block then
                return nil, "Invalid coverage entry at line " .. i
            end

            local key = string.format(
                "%s:%d.%d,%d.%d",
                block.file,
                block.start_line,
                block.start_col,
                block.end_line,
                block.end_col
            )

            local existing = seen[key]

            if existing then
                if existing.statements ~= block.statements then
                    return nil, "Inconsistent coverage block"
                end

                if mode == "set" then
                    existing.count = math.max(
                        existing.count,
                        block.count
                    )
                else
                    existing.count = existing.count + block.count
                end
            else
                seen[key] = block
            end
        end
    end

    for _, block in pairs(seen) do
        local file = block.file
        local package = file:match("^(.*)/[^/]+$") or "."

        if not result.packages[package] then
            result.packages[package] = {
                name = package,
                files = {},
                stats = new_stats(),
            }
        end

        if not result.files[file] then
            result.files[file] = {
                path = file,
                package = package,
                blocks = {},
                stats = new_stats(),
            }

            result.packages[package].files[file] =
                result.files[file]
        end

        local file_data = result.files[file]
        local package_data = result.packages[package]

        table.insert(file_data.blocks, block)

        update_stats(file_data.stats, block)
        update_stats(package_data.stats, block)
        update_stats(result.stats, block)
    end

    for _, file in pairs(result.files) do
        table.sort(file.blocks, function(a, b)
            if a.start_line == b.start_line then
                return a.start_col < b.start_col
            end

            return a.start_line < b.start_line
        end)

        finalize_stats(file.stats)
    end

    for _, package in pairs(result.packages) do
        finalize_stats(package.stats)
    end

    finalize_stats(result.stats)

    return result
end

return M

