local M = {}

local function is_array(value)
    return type(value) == "table"
        and vim.islist(value)
end

local function get_kind(item, value)
    if item.kind then
        return item.kind
    end

    if item.values then
        return "enum"
    end

    if is_array(value) then
        return "array"
    end

    return type(value)
end

local function format_input(item, value)
    if item.format then
        return tostring(item.format(value))
    end

    if type(value) == "table" then
        if vim.tbl_isempty(value) then
            return "[]"
        end

        return vim.json.encode(value)
    end

    if value == nil then
        return ""
    end

    return tostring(value)
end

function M.validate(item, value)
    local kind = get_kind(item, value)

    if kind == "boolean" then
        if type(value) ~= "boolean" then
            return false, "Expected a boolean"
        end

    elseif kind == "number"
        or kind == "integer" then

        if type(value) ~= "number"
            or value ~= value
            or value == math.huge
            or value == -math.huge then

            return false, "Expected a finite number"
        end

        if (kind == "integer" or item.integer)
            and value % 1 ~= 0 then

            return false, "Expected an integer"
        end

        if item.min ~= nil
            and value < item.min then

            return false,
                "Minimum value: " .. item.min
        end

        if item.max ~= nil
            and value > item.max then

            return false,
                "Maximum value: " .. item.max
        end

    elseif kind == "string" then
        if type(value) ~= "string" then
            return false, "Expected a string"
        end

        if item.allow_empty == false
            and value == "" then

            return false,
                "Value cannot be empty"
        end

    elseif kind == "enum" then
        if not vim.tbl_contains(
            item.values or {},
            value
        ) then
            return false, "Invalid option"
        end

    elseif kind == "array" then
        if not is_array(value) then
            return false, "Expected an array"
        end

        if item.element_type then
            for index, element in ipairs(value) do
                if type(element) ~= item.element_type then
                    return false, string.format(
                        "Element %d must be %s",
                        index,
                        item.element_type
                    )
                end
            end
        end
    end

    if item.validate then
        return item.validate(value)
    end

    return true
end

function M.parse(item, input, current)
    if item.parse then
        return item.parse(input)
    end

    local kind = get_kind(item, current)

    if kind == "number"
        or kind == "integer" then

        local value = tonumber(input)

        if value == nil then
            return nil, "Invalid number"
        end

        return value
    end

    if kind == "array" then
        local ok, value = pcall(
            vim.json.decode,
            input
        )

        if not ok then
            return nil, "Invalid JSON array"
        end

        if not is_array(value) then
            return nil, "Expected a JSON array"
        end

        return value
    end

    return input
end


-- Prompting is shared by forms and settings; callers own validation, persistence
-- and their liveness checks. Form parsing keeps its historical typed transform.
function M.edit(item, current, options)
    local function alive() return not options.alive or options.alive() end
    local function deliver(value)
        if not alive() then return end
        if options.form and item.parse then
            local parsed, err = item.parse(value)
            if parsed == nil then options.error(err or "Invalid value"); return end
            value = parsed
        end
        options.apply(value)
    end
    local kind = get_kind(item, current)
    if kind == "boolean" then deliver(not current); return end
    if kind == "enum" then
        vim.ui.select(item.values or {}, {
            prompt = item.label,
            format_item = function(value)
                return tostring(value) .. (value == current and (options.form and " (active)" or " (current)") or "")
            end,
        }, function(value) if value ~= nil then deliver(value) end end)
        return
    end
    local prompt = item.label
    if (kind == "number" or kind == "integer") and item.min ~= nil and item.max ~= nil then
        prompt = options.form and string.format("%s [%g-%g]", prompt, item.min, item.max)
            or string.format("%s (%s - %s)", prompt, item.min, item.max)
    elseif kind == "array" then prompt = prompt .. " (JSON array)" end
    local default = format_input(item, current)
    if options.form then
        default = kind == "array" and vim.json.encode(current) or tostring(current)
    end
    vim.ui.input({ prompt = prompt .. ": ", default = default }, function(input)
        if input == nil or not alive() then return end
        local schema = item
        if options.form then schema = vim.tbl_extend("force", {}, item, { parse = false }) end
        local value, err = M.parse(schema, input, current)
        if value == nil then options.error(err or "Invalid value"); return end
        deliver(value)
    end)
end

return M
