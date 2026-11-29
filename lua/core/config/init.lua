local M = {}

local storage = require("core.config.storage")
local schema = require("core.config.schema")

function M.new(options)
    local config = {}

    config.schema = options.schema
    config.validate = options.validate or schema.validate

    config.read_json = storage.read
    config.write_json = storage.write

    local directory = options.directory

    local path = vim.fs.joinpath(
        directory,
        "config.json"
    )

    local index = schema.index(config.schema)

    function config.defaults()
        return schema.defaults(config.schema)
    end

    local values = config.defaults()

    local function commit(updated)
        local ok, err = config.write_json(
            path,
            updated
        )

        if not ok then
            return nil, err
        end

        values = updated

        return true
    end

    function config.load()
        if not storage.exists(path) then
            return true
        end

        local data, err = config.read_json(path)

        if not data then
            return nil, err
        end

        local loaded = config.defaults()

        for _, item in ipairs(config.schema) do
            local value = data[item.key]

            if value ~= nil
                and config.validate(item, value) then
                loaded[item.key] = vim.deepcopy(value)
            end
        end

        values = loaded

        return true
    end

    function config.get()
        return vim.deepcopy(values)
    end

    function config.set(key, value)
        local item = index[key]

        if not item
            or not config.validate(item, value) then
            return nil, "Invalid setting: " .. key
        end

        local updated = config.get()

        updated[key] = vim.deepcopy(value)

        return commit(updated)
    end

    function config.reset(key)
        local item = index[key]

        if not item then
            return nil, "Unknown setting"
        end

        return config.set(
            key,
            vim.deepcopy(item.default)
        )
    end

    function config.reset_many(keys)
        local updated = config.get()

        for _, key in ipairs(keys) do
            local item = index[key]

            if not item then
                return nil, "Unknown setting: " .. key
            end

            updated[key] = vim.deepcopy(item.default)
        end

        return commit(updated)
    end

    function config.reset_all()
        return commit(config.defaults())
    end

    function config.get_directory()
        return directory
    end

    function config.get_path()
        return path
    end

    local ok, err = config.load()

    if not ok then
        vim.notify(err, vim.log.levels.WARN, {
            title = options.title or "Configuration",
        })
    end

    return config
end

M.nested = require("core.config.nested").new

return M
