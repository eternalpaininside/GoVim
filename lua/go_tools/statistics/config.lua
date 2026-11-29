local M = {}

M.schema = {
    {
        key = "include_tests",
        label = "Include tests",
        kind = "boolean",
        default = true,
    },
    {
        key = "include_generated",
        label = "Include generated files",
        kind = "boolean",
        default = false,
    },
    {
        key = "include_vendor",
        label = "Include vendor",
        kind = "boolean",
        default = false,
    },
    {
        key = "include_hidden",
        label = "Include hidden files",
        kind = "boolean",
        default = false,
    },
    {
        key = "respect_gitignore",
        label = "Respect gitignore",
        kind = "boolean",
        default = true,
    },
    {
        key = "include_documentation",
        label = "Include documentation",
        kind = "boolean",
        default = true,
    },
    {
        key = "include_configuration",
        label = "Include configuration files",
        kind = "boolean",
        default = true,
    },
    {
        key = "include_dependencies",
        label = "Include dependencies",
        kind = "boolean",
        default = true,
    },
    {
        key = "include_git",
        label = "Include Git statistics",
        kind = "boolean",
        default = true,
    },
    {
        key = "incremental",
        label = "Incremental analysis",
        kind = "boolean",
        default = true,
    },
    {
        key = "autosave",
        label = "Autosave",
        kind = "boolean",
        default = true,
    },
    {
        key = "auto_save_snapshot",
        label = "Auto save snapshot",
        kind = "boolean",
        default = true,
    },
    {
        key = "auto_restore_snapshot",
        label = "Auto restore snapshot",
        kind = "boolean",
        default = true,
    },
    {
        key = "max_history",
        label = "Maximum history size",
        kind = "string",
        default = "0",
    },
    {
        key = "batch_size",
        label = "Files per batch",
        kind = "string",
        default = "25",
    },
    {
        key = "default_tab",
        label = "Default tab",
        kind = "enum",
        values = {
            "Overview",
            "Packages",
            "Files",
            "History",
        },
        default = "Overview",
    },
    {
        key = "default_sort",
        label = "Default sort",
        kind = "enum",
        values = {
            "name",
            "code",
            "lines",
            "comments",
            "complexity",
            "size",
        },
        default = "code",
    },
    {
        key = "descending",
        label = "Sort descending",
        kind = "boolean",
        default = true,
    },
    {
        key = "excluded_directories",
        label = "Excluded directories",
        kind = "array",
        default = {},
    },
    {
        key = "excluded_extensions",
        label = "Excluded extensions",
        kind = "array",
        default = {},
    },
}

local directory = vim.fs.joinpath(
    vim.fn.stdpath("data"),
    "project_statistics"
)

local path = vim.fs.joinpath(
    directory,
    "config.json"
)

local index = {}

for _, item in ipairs(M.schema) do
    index[item.key] = item
end

function M.defaults()
    local result = {}

    for _, item in ipairs(M.schema) do
        result[item.key] = vim.deepcopy(item.default)
    end

    return result
end

local values = M.defaults()

function M.validate(item, value)
    if item.key == "batch_size"
        or item.key == "max_history" then

        local number = tonumber(value)

        if not number or number % 1 ~= 0 then
            return false
        end

        if item.key == "batch_size" then
            return number >= 1 and number <= 1000
        end

        return number >= 0
    end

    if item.kind == "boolean" then
        return type(value) == "boolean"
    end

    if item.kind == "string" then
        return type(value) == "string"
    end

    if item.kind == "enum" then
        return vim.tbl_contains(item.values, value)
    end

    if item.kind == "array" then
        if type(value) ~= "table"
            or not vim.islist(value) then
            return false
        end

        for _, entry in ipairs(value) do
            if type(entry) ~= "string"
                or entry == "" then
                return false
            end
        end

        return true
    end

    return false
end

function M.read_json(file)
    local ok, result = pcall(function()
        return vim.json.decode(
            table.concat(vim.fn.readfile(file), "\n")
        )
    end)

    if not ok or type(result) ~= "table" then
        return nil, "Cannot read JSON: " .. file
    end

    return result
end

function M.write_json(file, data)
    local temporary = file
        .. ".tmp-"
        .. tostring(vim.uv.os_getpid())

    local ok, err = pcall(function()
        vim.fn.mkdir(vim.fs.dirname(file), "p")

        local encoded = vim.json.encode(data)

        if vim.fn.writefile({ encoded }, temporary) ~= 0 then
            error("Cannot write JSON")
        end

        local renamed, rename_error =
            vim.uv.fs_rename(temporary, file)

        if not renamed then
            error(rename_error)
        end
    end)

    if not ok then
        vim.fn.delete(temporary)
        return nil, tostring(err)
    end

    return true
end

function M.load()
    if vim.fn.filereadable(path) ~= 1 then
        return true
    end

    local data, err = M.read_json(path)

    if not data then
        return nil, err
    end

    local loaded = M.defaults()

    for _, item in ipairs(M.schema) do
        local value = data[item.key]

        if value ~= nil and M.validate(item, value) then
            loaded[item.key] = vim.deepcopy(value)
        end
    end

    values = loaded

    return true
end

function M.get()
    return vim.deepcopy(values)
end

function M.set(key, value)
    local item = index[key]

    if not item or not M.validate(item, value) then
        return nil, "Invalid setting: " .. key
    end

    local updated = M.get()

    updated[key] = vim.deepcopy(value)

    local ok, err = M.write_json(path, updated)

    if not ok then
        return nil, err
    end

    values = updated

    return true
end

function M.reset(key)
    local item = index[key]

    if not item then
        return nil, "Unknown setting"
    end

    return M.set(key, vim.deepcopy(item.default))
end

function M.reset_many(keys)
    local updated = M.get()

    for _, key in ipairs(keys) do
        local item = index[key]

        if not item then
            return nil, "Unknown setting: " .. key
        end

        updated[key] = vim.deepcopy(
            item.default
        )
    end

    local ok, err = M.write_json(
        path,
        updated
    )

    if not ok then
        return nil, err
    end

    values = updated

    return true
end

function M.reset_all()
    local updated = M.defaults()

    local ok, err = M.write_json(path, updated)

    if not ok then
        return nil, err
    end

    values = updated

    return true
end

function M.get_directory()
    return directory
end

function M.get_path()
    return path
end

local ok, err = M.load()

if not ok then
    vim.notify(err, vim.log.levels.WARN, {
        title = "Project Statistics",
    })
end

return M
