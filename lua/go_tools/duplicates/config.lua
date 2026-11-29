local M = {}

local uv = vim.uv or vim.loop

local config_path = vim.fn.stdpath("data")
    .. "/duplicates/config.json"

local defaults = {
    detection = {
        exact = true,
        structural = true,
        similar = true,

        min_tokens = 30,
        min_lines = 5,

        threshold = 0.8,
        qgram_size = 3,

        allow_same_file = true,
        remove_nested = true,
    },

    normalization = {
        normalize_identifiers = true,
        normalize_literals = true,

        ignore_comments = false,

        preserve_builtin_types = true,
        preserve_builtin_functions = true,
    },

    scope = {
        ignore_tests = true,
        ignore_generated = true,
        ignore_vendor = true,
        ignore_hidden = true,

        include_functions = true,
        include_methods = true,
        include_anonymous = true,
        include_blocks = true,

        same_kind_only = true,

        excluded_directories = {},
        excluded_files = {},
    },

    editor = {
        lens = true,
        clickable_lens = true,

        signs = true,
        highlight = false,

        auto_refresh = true,
        debounce = 1000,
    },

    storage = {
        cache = true,
        auto_history = true,

        max_snapshots = 0,
        retention_days = 0,
    },

    appearance = {
        default_tab = "overview",
        default_sort = "size",

        descending = true,
        show_similarity = true,
    },
}

local rules = {
    ["detection.min_tokens"] = {
        min = 1,
        max = 100000,
        integer = true,
    },

    ["detection.min_lines"] = {
        min = 1,
        max = 100000,
        integer = true,
    },

    ["detection.threshold"] = {
        min = 0.01,
        max = 1,
    },

    ["detection.qgram_size"] = {
        min = 1,
        max = 32,
        integer = true,
    },

    ["editor.debounce"] = {
        min = 100,
        max = 60000,
        integer = true,
    },

    ["storage.max_snapshots"] = {
        min = 0,
        max = 100000,
        integer = true,
    },

    ["storage.retention_days"] = {
        min = 0,
        max = 36500,
        integer = true,
    },

    ["appearance.default_tab"] = {
        enum = {
            "overview",
            "groups",
            "files",
            "packages",
            "history",
        },
    },

    ["appearance.default_sort"] = {
        enum = {
            "size",
            "similarity",
            "occurrences",
            "density",
            "name",
        },
    },
}

local state = vim.deepcopy(defaults)
local listeners = {}

local function validate(section, key, value)
    local category = defaults[section]

    if not category then
        return false, "Unknown section: " .. section
    end

    local expected = category[key]

    if expected == nil then
        return false, "Unknown setting: " .. key
    end

    if type(value) ~= type(expected) then
        return false, "Invalid value type"
    end

    local rule = rules[section .. "." .. key]

    if type(value) == "number" then
        if value ~= value
            or value == math.huge
            or value == -math.huge then
            return false, "Invalid number"
        end
    end

    if rule then
        if rule.min and value < rule.min then
            return false, "Value below minimum"
        end

        if rule.max and value > rule.max then
            return false, "Value above maximum"
        end

        if rule.integer and value % 1 ~= 0 then
            return false, "Expected integer"
        end

        if rule.enum
            and not vim.tbl_contains(
                rule.enum,
                value
            ) then

            return false, "Invalid option"
        end
    end

    if type(expected) == "table" then
        if not vim.islist(value) then
            return false, "Expected array"
        end

        for _, item in ipairs(value) do
            if type(item) ~= "string"
                or item == "" then

                return false, "Invalid array item"
            end
        end
    end

    return true
end

local function notify(section, key, value)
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
            vim.notify(
                tostring(err),
                vim.log.levels.ERROR
            )
        end
    end
end

local function atomic_write(path, content)
    vim.fn.mkdir(
        vim.fs.dirname(path),
        "p"
    )

    local temporary = path
        .. "."
        .. tostring(uv.hrtime())
        .. ".tmp"

    local file, err = io.open(temporary, "wb")

    if not file then
        return nil, err
    end

    local written, write_error =
        file:write(content)

    local closed, close_error = file:close()

    if not written or not closed then
        os.remove(temporary)

        return nil, write_error or close_error
    end

    local renamed, rename_error =
        os.rename(temporary, path)

    if not renamed then
        os.remove(temporary)
        return nil, rename_error
    end

    return true
end

function M.get_path()
    return config_path
end

function M.defaults()
    return vim.deepcopy(defaults)
end

function M.schema()
    return vim.deepcopy(rules)
end

function M.validate(section, key, value)
    return validate(section, key, value)
end

function M.get(section, key)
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

function M.save()
    local ok, content = pcall(
        vim.json.encode,
        state
    )

    if not ok then
        return nil, content
    end

    return atomic_write(config_path, content)
end

function M.load()
    local file = io.open(config_path, "rb")

    if not file then
        return true
    end

    local content = file:read("*a")
    file:close()

    local ok, decoded = pcall(
        vim.json.decode,
        content
    )

    if not ok or type(decoded) ~= "table" then
        return nil, "Invalid configuration file"
    end

    local loaded = vim.deepcopy(defaults)

    for section, category in pairs(decoded) do
        if defaults[section]
            and type(category) == "table" then

            for key, value in pairs(category) do
                if validate(section, key, value) then
                    loaded[section][key] =
                        vim.deepcopy(value)
                end
            end
        end
    end

    state = loaded

    notify(nil, nil, state)

    return true
end

local function commit(next_state, section, key, value)
    local previous = state

    state = next_state

    local ok, err = M.save()

    if not ok then
        state = previous
        return nil, err
    end

    notify(section, key, value)

    return true
end

function M.set(section, key, value)
    local valid, err = validate(
        section,
        key,
        value
    )

    if not valid then
        return nil, err
    end

    local next_state = vim.deepcopy(state)

    next_state[section][key] =
        vim.deepcopy(value)

    return commit(
        next_state,
        section,
        key,
        value
    )
end

function M.reset(section, key)
    if not defaults[section] then
        return nil, "Unknown section"
    end

    if key then
        if defaults[section][key] == nil then
            return nil, "Unknown setting"
        end

        return M.set(
            section,
            key,
            defaults[section][key]
        )
    end

    local next_state = vim.deepcopy(state)

    next_state[section] =
        vim.deepcopy(defaults[section])

    return commit(
        next_state,
        section,
        nil,
        next_state[section]
    )
end

function M.reset_all()
    local next_state = vim.deepcopy(defaults)

    return commit(
        next_state,
        nil,
        nil,
        next_state
    )
end

function M.subscribe(callback)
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

function M.setup(options)
    options = options or {}

    if options.path then
        config_path = options.path
    end

    state = vim.deepcopy(defaults)

    return M.load()
end

function M.scanner_options()
    local scope = state.scope

    return {
        ignore_tests = scope.ignore_tests,
        ignore_generated = scope.ignore_generated,
        ignore_vendor = scope.ignore_vendor,
        ignore_hidden = scope.ignore_hidden,

        excluded_directories =
            vim.deepcopy(scope.excluded_directories),

        excluded_files =
            vim.deepcopy(scope.excluded_files),
    }
end

function M.detector_options(mode)
    local options = vim.deepcopy(
        state.normalization
    )

    options.mode = mode or "structural"

    options.min_tokens =
        state.detection.min_tokens

    options.min_lines =
        state.detection.min_lines

    options.allow_same_file =
        state.detection.allow_same_file

    return options
end

function M.similarity_options()
    local options = M.detector_options()

    options.mode = nil

    options.threshold =
        state.detection.threshold

    options.qgram_size =
        state.detection.qgram_size

    options.include_functions =
        state.scope.include_functions

    options.include_methods =
        state.scope.include_methods

    options.include_anonymous =
        state.scope.include_anonymous

    options.include_blocks =
        state.scope.include_blocks

    options.same_kind_only =
        state.scope.same_kind_only

    return options
end

function M.grouping_options()
    return {
        remove_nested =
            state.detection.remove_nested,
    }
end

function M.statistics_options()
    return {
        ignore_comments =
            state.normalization.ignore_comments,
    }
end

return M
