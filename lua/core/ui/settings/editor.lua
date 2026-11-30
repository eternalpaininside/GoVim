local M = {}
local value_editor = require("core.ui.value")
M.validate, M.parse = value_editor.validate, value_editor.parse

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
        navigation.set_focus(windows, state, "settings")
        return
    end
    local category, item, value = get_current(state)
    if not item then return end
    value_editor.edit(item, value, {
        alive = function() return alive(windows) end,
        error = function(err) notify(err, vim.log.levels.ERROR) end,
        apply = function(updated) M.update(windows, state, category, item, updated) end,
    })
end
-- Confirmation

local function confirm(prompt, callback)
    require("core.ui.actions").confirm(prompt, "Reset", callback)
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
