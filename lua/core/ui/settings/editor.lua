local M = {}

local navigation = require(
    "core.ui.settings.navigation"
)

local function notify(message, level)
    vim.notify(
        message,
        level or vim.log.levels.INFO,
        { title = "GoVim Settings" }
    )
end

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

-- Validation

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

-- Parsing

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

-- State

local function alive(windows)
    return windows.settings:valid()
        and windows.categories:valid()
end

local function refresh(windows, state)
    if not alive(windows) then
        return
    end

    state.values = vim.deepcopy(
        state.adapter.get()
    )

    navigation.refresh(windows, state)
    navigation.focus(windows, state)
end

local function get_current(state)
    local category = navigation.get_category(state)
    local item = navigation.get_option(state)

    if not category or not item then
        return nil
    end

    local value = state.values[
        category.id
    ][item.key]

    return category, item, value
end

-- Update

function M.update(
    windows,
    state,
    category,
    item,
    value
)
    if not alive(windows) then
        return
    end

    local valid, validation_error =
        M.validate(item, value)

    if not valid then
        notify(
            validation_error or "Invalid value",
            vim.log.levels.ERROR
        )

        return
    end

    local ok, err = state.adapter.set(
        category.id,
        item.key,
        value
    )

    if not ok then
        notify(
            err or "Failed to save setting",
            vim.log.levels.ERROR
        )

        return
    end

    refresh(windows, state)
end

-- Editing

function M.edit(windows, state)
    if state.focus == "categories" then
        navigation.set_focus(
            windows,
            state,
            "settings"
        )

        return
    end

    local category, item, value =
        get_current(state)

    if not item then
        return
    end

    local kind = get_kind(item, value)

    if kind == "boolean" then
        M.update(
            windows,
            state,
            category,
            item,
            not value
        )

        return
    end

    if kind == "enum" then
        vim.ui.select(
            item.values or {},
            {
                prompt = item.label,

                format_item = function(option)
                    local text = tostring(option)

                    if option == value then
                        return text .. " (current)"
                    end

                    return text
                end,
            },
            function(selected)
                if selected == nil then
                    return
                end

                M.update(
                    windows,
                    state,
                    category,
                    item,
                    selected
                )
            end
        )

        return
    end

    local prompt = item.label

    if kind == "number"
        or kind == "integer" then

        if item.min ~= nil
            and item.max ~= nil then

            prompt = string.format(
                "%s (%s - %s)",
                prompt,
                item.min,
                item.max
            )
        end

    elseif kind == "array" then
        prompt = prompt .. " (JSON array)"
    end

    vim.ui.input(
        {
            prompt = prompt .. ": ",
            default = format_input(item, value),
        },
        function(input)
            if input == nil then
                return
            end

            local parsed, err = M.parse(
                item,
                input,
                value
            )

            if parsed == nil then
                notify(
                    err or "Invalid value",
                    vim.log.levels.ERROR
                )

                return
            end

            M.update(
                windows,
                state,
                category,
                item,
                parsed
            )
        end
    )
end

-- Confirmation

local function confirm(prompt, callback)
    vim.ui.select(
        { "Cancel", "Reset" },
        { prompt = prompt },
        function(choice)
            if choice == "Reset" then
                callback()
            end
        end
    )
end

-- Reset current setting

function M.reset(windows, state)
    if state.focus ~= "settings" then
        return
    end

    local category, item, value =
        get_current(state)

    if not item then
        return
    end

    local default = state.defaults[
        category.id
    ][item.key]

    if vim.deep_equal(value, default) then
        return
    end

    local ok, err = state.adapter.reset(
        category.id,
        item.key
    )

    if not ok then
        notify(
            err or "Failed to reset setting",
            vim.log.levels.ERROR
        )

        return
    end

    refresh(windows, state)
end

-- Reset category

function M.reset_category(windows, state)
    local category =
        navigation.get_category(state)

    if not category then
        return
    end

    confirm(
        "Reset " .. category.label .. " settings?",
        function()
            if not alive(windows) then
                return
            end

            local ok, err =
                state.adapter.reset_category(
                    category.id
                )

            if not ok then
                notify(
                    err or "Failed to reset category",
                    vim.log.levels.ERROR
                )

                return
            end

            refresh(windows, state)

            notify(
                category.label .. " settings reset"
            )
        end
    )
end

-- Reset everything

function M.reset_all(windows, state)
    confirm(
        "Reset all " .. state.title .. "?",
        function()
            if not alive(windows) then
                return
            end

            local ok, err =
                state.adapter.reset_all()

            if not ok then
                notify(
                    err or "Failed to reset settings",
                    vim.log.levels.ERROR
                )

                return
            end

            refresh(windows, state)

            notify("All settings reset")
        end
    )
end

-- Keymaps

function M.bind(windows, state)
    local panels = {
        windows.categories,
        windows.settings,
    }

    for _, window in ipairs(panels) do
        window:map("<CR>", function()
            M.edit(windows, state)
        end)

        window:map("r", function()
            M.reset(windows, state)
        end)

        window:map("R", function()
            M.reset_category(windows, state)
        end)

        window:map("X", function()
            M.reset_all(windows, state)
        end)
    end
end

return M
