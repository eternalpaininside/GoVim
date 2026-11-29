local M = {}

local analyzer = require("go_tools.duplicates.analyzer")
local config = require("go_tools.duplicates.config")

local channel

local function emit(event, id, payload)
    vim.rpcnotify(
        channel,
        "nvim_exec_lua",
        [[
            require("go_tools.duplicates.runner")
                .on_event(...)
        ]],
        {
            event,
            id,
            payload,
        }
    )
end

function M.setup(parent_channel)
    channel = parent_channel

    vim.notify = function(message, level)
        emit("notification", 0, {
            message = tostring(message),
            level = level or vim.log.levels.INFO,
        })
    end
end

function M.analyze(id, root)
    analyzer.set_progress_callback(function(stage)
        emit("progress", id, stage)
    end)

    local ok, result, err = xpcall(function()
        local loaded, load_error = config.load()

        if not loaded then
            return nil, load_error
        end

        return analyzer.analyze(root)
    end, debug.traceback)

    analyzer.set_progress_callback(nil)

    if not ok then
        emit("error", id, tostring(result))
        return
    end

    if not result then
        emit(
            "error",
            id,
            tostring(err or "Analysis failed")
        )

        return
    end

    emit("result", id, result)
end

function M.clear_cache(root)
    analyzer.clear_cache(root)
end

return M
