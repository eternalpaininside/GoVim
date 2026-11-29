local M = {}

function M.flat(options)
    local config = options.config
    local numeric = options.numeric or {}
    local descriptions = options.descriptions or {}

    local schema_index = {}
    local category_index = {}
    local categories = {}

    for _, item in ipairs(config.schema) do
        schema_index[item.key] = item
    end

    local function to_ui(key, value)
        if numeric[key] then
            return tonumber(value)
        end

        return vim.deepcopy(value)
    end

    local function to_config(key, value)
        if numeric[key] then
            return tostring(value)
        end

        return vim.deepcopy(value)
    end

    local function build_option(key)
        local source = assert(
            schema_index[key],
            "Unknown setting: " .. key
        )

        local item = vim.deepcopy(source)
        local rule = numeric[key]

        item.description = descriptions[key] or ""

        if rule then
            item.kind = "integer"
            item.min = rule.min
            item.max = rule.max
            item.default = tonumber(source.default)
        elseif item.kind == "array" then
            item.element_type = "string"
        elseif item.kind == "string" then
            item.allow_empty = options.allow_empty
        end

        item.validate = function(value)
            if not config.validate(
                source,
                to_config(key, value)
            ) then
                return false, "Invalid setting: " .. key
            end

            return true
        end

        return item
    end

    for _, category in ipairs(options.categories) do
        category_index[category.id] = category

        local entry = {
            id = category.id,
            label = category.label,
            description = category.description,
            options = {},
        }

        for _, key in ipairs(category.keys) do
            entry.options[#entry.options + 1] =
                build_option(key)
        end

        categories[#categories + 1] = entry
    end

    local function group_values(values)
        local result = {}

        for _, category in ipairs(options.categories) do
            local entry = {}

            for _, key in ipairs(category.keys) do
                entry[key] = to_ui(key, values[key])
            end

            result[category.id] = entry
        end

        return result
    end

    return {
        title = options.title,
        categories = categories,
        defaults = group_values(config.defaults()),

        adapter = {
            get = function()
                return group_values(config.get())
            end,

            set = function(_, key, value)
                return config.set(key, to_config(key, value))
            end,

            reset = function(_, key)
                return config.reset(key)
            end,

            reset_category = function(id)
                local category = category_index[id]

                if not category then
                    return nil, "Unknown category: " .. id
                end

                return config.reset_many(category.keys)
            end,

            reset_all = config.reset_all,
        },
    }
end

return M

