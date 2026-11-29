local M = {}

function M.index(schema)
    local result = {}

    for _, item in ipairs(schema) do
        result[item.key] = item
    end

    return result
end

function M.defaults(schema)
    local result = {}

    for _, item in ipairs(schema) do
        result[item.key] = vim.deepcopy(item.default)
    end

    return result
end

local function validate_number(item, value)
    local number = value

    if item.coerce then
        number = tonumber(value)
    end

    if type(number) ~= "number"
        or number ~= number
        or math.abs(number) == math.huge then
        return false
    end

    if item.integer and number % 1 ~= 0 then
        return false
    end

    if item.min ~= nil and number < item.min then
        return false
    end

    if item.max ~= nil and number > item.max then
        return false
    end

    return true
end

local function validate_string(item, value)
    if type(value) ~= "string" then
        return false
    end

    if item.allow_empty == false and value == "" then
        return false
    end

    for _, forbidden in ipairs(item.forbidden or {}) do
        if value:find(forbidden, 1, true) then
            return false
        end
    end

    return true
end

local function validate_array(item, value)
    if type(value) ~= "table"
        or not vim.islist(value) then
        return false
    end

    for _, entry in ipairs(value) do
        if not M.validate(
            item.element or { kind = "string" },
            entry
        ) then
            return false
        end
    end

    return true
end

function M.validate(item, value)
    if item.validator then
        return item.validator(value)
    end

    local kind = item.kind

    if item.numeric then
        return validate_number(item.numeric, value)

    elseif kind == "boolean" then
        return type(value) == "boolean"

    elseif kind == "string" then
        return validate_string(item, value)

    elseif kind == "enum" then
        return vim.tbl_contains(item.values, value)

    elseif kind == "integer" then
        local rule = vim.tbl_extend(
            "force",
            item,
            { integer = true }
        )

        return validate_number(rule, value)

    elseif kind == "number" then
        return validate_number(item, value)

    elseif kind == "array" then
        return validate_array(item, value)
    end

    return false
end

return M
