local M = {}

local path = vim.fn.stdpath("data")
    .. "/pprof/config.json"

local defaults = {
    benchtime = "5s",
    memprofilerate = 524288,
    mutexprofilefraction = 1,
    blockprofilerate = 1,
    max_profiles = 0,
    retention_days = 0,
    auto_cleanup = false,
}

local fields = {
    {
        key = "benchtime",
        name = "Benchmark duration",
        description = "Examples: 5s, 500ms, 1000x",
        type = "duration",
    },
    {
        key = "memprofilerate",
        name = "Memory profile rate",
        description = "Sampling interval in bytes",
        type = "integer",
        min = 1,
    },
    {
        key = "mutexprofilefraction",
        name = "Mutex profile fraction",
        description = "Sample one in N contention events",
        type = "integer",
        min = 1,
    },
    {
        key = "blockprofilerate",
        name = "Block profile rate",
        description = "Sampling interval in nanoseconds",
        type = "integer",
        min = 1,
    },
    {
        key = "max_profiles",
        name = "Max saved profiles",
        description = "Per project; 0 = unlimited",
        type = "integer",
        min = 0,
    },
    {
        key = "retention_days",
        name = "Retention days",
        description = "0 = unlimited",
        type = "integer",
        min = 0,
    },
    {
        key = "auto_cleanup",
        name = "Automatic cleanup",
        description = "Clean history after profiling",
        type = "boolean",
    },
}

local function notify(message, level)
    vim.notify(message, level or vim.log.levels.INFO, {
        title = "Pprof Configuration",
    })
end

-- Validation

local function validate(field, value)
    if field.type == "boolean" then
        if type(value) ~= "boolean" then
            return nil
        end

        return value
    end

    if field.type == "integer" then
        local number = tonumber(value)

        if not number
            or number ~= math.floor(number)
            or number < field.min
            or number > 2147483647
        then
            return nil
        end

        return number
    end

    if field.type == "duration" then
        if type(value) ~= "string" then
            return nil
        end

        value = vim.trim(value)

        local count = value:match("^(%d+)x$")

        if count and tonumber(count) > 0 then
            return value
        end

        local number, unit = value:match(
            "^(%d+%.?%d*)(%a+)$"
        )

        local units = {
            ns = true,
            us = true,
            ms = true,
            s = true,
            m = true,
            h = true,
        }

        if number
            and tonumber(number) > 0
            and units[unit]
        then
            return value
        end
    end

    return nil
end

-- Storage

function M.load()
    local config = vim.deepcopy(defaults)

    if vim.fn.filereadable(path) ~= 1 then
        return config
    end

    local ok, saved = pcall(function()
        return vim.json.decode(
            table.concat(
                vim.fn.readfile(path),
                "\n"
            )
        )
    end)

    if not ok or type(saved) ~= "table" then
        notify(
            "Invalid configuration file",
            vim.log.levels.WARN
        )

        return config
    end

    for _, field in ipairs(fields) do
        local value = validate(
            field,
            saved[field.key]
        )

        if value ~= nil then
            config[field.key] = value
        end
    end

    return config
end

function M.save(config)
    vim.fn.mkdir(
        vim.fs.dirname(path),
        "p"
    )

    local ok, result = pcall(
        vim.fn.writefile,
        { vim.json.encode(config) },
        path
    )

    if not ok or result ~= 0 then
        notify(
            "Cannot save configuration",
            vim.log.levels.ERROR
        )

        return false
    end

    return true
end

function M.reset()
    return M.save(
        vim.deepcopy(defaults)
    )
end

-- Interface

local function format_value(value)
    if type(value) == "boolean" then
        return value and "Enabled" or "Disabled"
    end

    return tostring(value)
end

function M.open()
    local config = M.load()
    local items = {}

    for i, field in ipairs(fields) do
        table.insert(items, {
            idx = i,
            text = field.name
                .. " "
                .. format_value(config[field.key]),
            field = field,
            value = config[field.key],
        })
    end

    table.insert(items, {
        idx = #items + 1,
        text = "Reset defaults",
        reset = true,
    })

    Snacks.picker({
        title = "Pprof Configuration",

        items = items,

        layout = {
            preset = "select",
        },

        format = function(item)
            if item.reset then
                return {
                    {
                        "Reset defaults",
                        "DiagnosticWarn",
                    },
                }
            end

            return {
                {
                    string.format(
                        "%-26s",
                        item.field.name
                    ),
                    "Title",
                },
                {
                    string.format(
                        "%-12s",
                        format_value(item.value)
                    ),
                    "DiagnosticOk",
                },
                {
                    item.field.description,
                    "Comment",
                },
            }
        end,

        confirm = function(picker, item)
            picker:close()

            if not item then
                return
            end

            if item.reset then
                local answer = vim.fn.confirm(
                    "Reset Pprof configuration?",
                    "&Yes\n&No",
                    2
                )

                if answer == 1 then
                    M.reset()
                end

                vim.schedule(M.open)
                return
            end

            local field = item.field

            if field.type == "boolean" then
                config[field.key] =
                    not config[field.key]

                M.save(config)

                vim.schedule(M.open)
                return
            end

            vim.ui.input({
                prompt = field.name .. ": ",
                default = tostring(
                    config[field.key]
                ),
            }, function(input)
                if input == nil then
                    vim.schedule(M.open)
                    return
                end

                local value = validate(
                    field,
                    input
                )

                if value == nil then
                    notify(
                        "Invalid value",
                        vim.log.levels.WARN
                    )

                    vim.schedule(M.open)
                    return
                end

                config[field.key] = value

                M.save(config)

                vim.schedule(M.open)
            end)
        end,
    })
end

return M
