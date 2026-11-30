local M = {}

local function normalize(action)
    if type(action) == "function" then
        return {
            handler = action,
            target = "context",
        }
    end

    return action
end

local function get_target(action, context)
    local target = action.target or "context"

    if target == "selected" then
        return context.selected
    elseif target == "current" then
        return context.current
    elseif target == "data" then
        return context.data
    end

    return context
end

local function notify(message)
    vim.notify(
        tostring(message),
        vim.log.levels.ERROR,
        { title = "GoVim Application" }
    )
end

function M.execute(definition, application, tab, selected)
    local action = normalize(definition)

    if not application:valid() then
        return
    end

    if tab.busy then
        return
    end

    local context = application:context(tab, selected)
    local target = get_target(action, context)

    if action.target == "selected" and target == nil then
        return
    end

    local function execute()
        if not application:valid() then
            return
        end

        if tab.busy then
            return
        end

        tab.busy = true

        local completed = false

        local function finish(result, err)
            if completed then
                return
            end

            completed = true
            tab.busy = false

            if not application:valid() then
                return
            end

            if err ~= nil then
                notify(err)
                application:render()
                return
            end

            if result == false then
                application:render()
                return
            end

            if action.refresh then
                application:load(tab, true)
            else
                application:render()
            end
        end

        if action.async then
            application:render()

            local ok, err = pcall(
                action.handler,
                target,
                context,
                function(result, action_error)
                    vim.schedule(function()
                        finish(result, action_error)
                    end)
                end
            )

            if not ok then
                finish(nil, err)
            end
        else
            local ok, result, err = pcall(
                action.handler,
                target,
                context
            )

            if not ok then
                finish(nil, result)
                return
            end

            finish(result, err)
        end
    end

    if action.confirm then
        vim.ui.select(
            { "Cancel", "Confirm" },
            { prompt = action.confirm },
            function(choice)
                if choice == "Confirm" then
                    execute()
                end
            end
        )
    else
        execute()
    end
end

function M.compile(definitions, application, tab)
    local result = {}

    for key, definition in pairs(definitions or {}) do
        local action = definition

        result[key] = function(selected)
            M.execute(
                action,
                application,
                tab,
                selected
            )
        end
    end

    return result
end

return M
