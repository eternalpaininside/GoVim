local storage = require("core.config.storage")

local M = {}

function M.new(options)
    local config = {}
    local defaults = vim.deepcopy(options.defaults)
    local state = vim.deepcopy(defaults)
    local path = options.path
    local listeners = {}

    config.validate = options.validate

    local function notify(message, level)
        vim.notify(message, level, {
            title = options.title or "Configuration",
        })
    end

    if options.expose_sections then
        for section, values in pairs(state) do
            config[section] = values
        end
    end

    local function apply(values)
        if options.expose_sections then
            for section, category in pairs(values) do
                for key, value in pairs(category) do
                    state[section][key] = vim.deepcopy(value)
                end
            end
        else
            state = values
        end
    end

    local function emit(section, key, value)
        for _, callback in ipairs(
            vim.list_extend({}, listeners)
        ) do
            local ok, err = pcall(
                callback,
                section,
                key,
                vim.deepcopy(value)
            )

            if not ok then
                notify(
                    tostring(err),
                    vim.log.levels.ERROR
                )
            end
        end
    end

    local function validate_config(values)
        if options.validate_config then
            return options.validate_config(values)
        end

        return true
    end

    local function commit(values, section, key, value)
        local ok, err = validate_config(values)

        if not ok then
            return nil, err
        end

        ok, err = storage.write(path, values)

        if not ok then
            return nil, err
        end

        apply(values)
        emit(section, key, value)

        return true
    end

    function config.defaults()
        return vim.deepcopy(defaults)
    end

    function config.get_path()
        return path
    end

    function config.get(section, key)
        if not section then
            return vim.deepcopy(state)
        end

        if not state[section] then
            return nil
        end

        if not key then
            return vim.deepcopy(state[section])
        end

        return vim.deepcopy(state[section][key])
    end

    function config.save()
        local ok, err = validate_config(state)

        if not ok then
            return nil, err
        end

        return storage.write(path, state)
    end

    function config.load()
        if not storage.exists(path) then
            return true
        end

        local decoded, err = storage.read(path)

        if not decoded then
            return nil, err
        end

        local loaded = config.defaults()

        for section, category in pairs(defaults) do
            local incoming = decoded[section]

            if type(incoming) == "table" then
                for key in pairs(category) do
                    local value = incoming[key]

                    if value ~= nil
                        and config.validate(
                            section,
                            key,
                            value
                        ) then

                        loaded[section][key] =
                            vim.deepcopy(value)
                    end
                end
            end
        end

        local ok, validation_error =
            validate_config(loaded)

        if not ok then
            return nil, validation_error
        end

        apply(loaded)

        emit(
            nil,
            nil,
            options.emit_state and state or nil
        )

        return true
    end

    function config.set(section, key, value)
        local ok, err = config.validate(
            section,
            key,
            value
        )

        if not ok then
            return nil, err
        end

        local updated = config.get()

        updated[section][key] =
            vim.deepcopy(value)

        if options.normalize then
            options.normalize(
                updated,
                section,
                key,
                value
            )
        end

        return commit(
            updated,
            section,
            key,
            value
        )
    end

    function config.reset_category(section)
        if not defaults[section] then
            return nil, "Unknown section"
        end

        local updated = config.get()

        updated[section] =
            vim.deepcopy(defaults[section])

        return commit(
            updated,
            section,
            nil,
            options.emit_state
                and updated[section]
                or nil
        )
    end

    function config.reset(section, key)
        if not defaults[section] then
            return nil, "Unknown section"
        end

        if key == nil and options.section_reset then
            return config.reset_category(section)
        end

        if defaults[section][key] == nil then
            return nil, "Unknown setting"
        end

        return config.set(
            section,
            key,
            vim.deepcopy(defaults[section][key])
        )
    end

    function config.reset_all()
        local updated = config.defaults()

        return commit(
            updated,
            nil,
            nil,
            options.emit_state and updated or nil
        )
    end

    function config.subscribe(callback)
        assert(
            type(callback) == "function",
            "Expected callback"
        )

        table.insert(listeners, callback)

        return function()
            for i, listener in ipairs(listeners) do
                if listener == callback then
                    table.remove(listeners, i)
                    return
                end
            end
        end
    end

    function config.setup(settings)
        settings = settings or {}

        if settings.path then
            path = settings.path
        end

        apply(config.defaults())

        return config.load()
    end

    if options.autoload then
        local ok, err = config.load()

        if not ok then
            notify(err, vim.log.levels.WARN)
        end
    end

    return config
end

return M
