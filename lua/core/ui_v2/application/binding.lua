local M = {}

function M.get(source, path, default)
    if path == nil or path == "" then
        return source
    end

    local value = source

    for key in path:gmatch("[^.]+") do
        if type(value) ~= "table" then
            return default
        end

        local index = tonumber(key) or key

        value = value[index]

        if value == nil then
            return default
        end
    end

    return value
end

function M.resolve(binding, context, default)
    if type(binding) == "function" then
        local value = binding(context)

        if value == nil then
            return default
        end

        return value
    end

    if type(binding) == "string" then
        return M.get(context, binding, default)
    end

    if type(binding) ~= "table" then
        if binding == nil then
            return default
        end

        return binding
    end

    local value

    if binding.path then
        value = M.get(context, binding.path)
    else
        value = binding.value
    end

    if value == nil then
        value = binding.default
    end

    if value == nil then
        value = default
    end

    if binding.transform then
        value = binding.transform(value, context)
    end

    return value
end

function M.accessor(path)
    return function(source)
        return M.get(source, path)
    end
end

function M.format(value, formatter, context)
    if formatter == nil then
        return value
    end

    if type(formatter) == "function" then
        return formatter(value, context)
    end

    if type(formatter) == "string" then
        if value == nil then
            return "N/A"
        end

        return string.format(formatter, value)
    end

    error("Invalid binding formatter")
end

return M
