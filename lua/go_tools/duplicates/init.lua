local M = {}

local config = require("go_tools.duplicates.config")
local scanner = require("go_tools.duplicates.scanner")
local runner = require("go_tools.duplicates.runner")
local view = require("go_tools.duplicates.view")

local results = {}

local function notify(message, level)
    vim.notify(
        tostring(message),
        level or vim.log.levels.INFO,
        {
            title = "Duplicate Detection",
        }
    )
end

function M.setup()
    return config.load()
end

function M.find_root(path)
    if not path or path == "" then
        path = vim.api.nvim_buf_get_name(0)
    end

    if path == "" then
        path = vim.uv.cwd()
    end

    return scanner.find_root(path)
end

function M.analyze(root, complete)
    local resolved, err = M.find_root(root)

    if not resolved then
        return nil, err or "Go project not found"
    end

    return runner.run(
        resolved,
        function(result, analysis_error)
            if result then
                results[resolved] = result
            end

            if complete then
                complete(result, analysis_error)
            end
        end
    )
end

function M.refresh(root, complete)
    local ok, err = M.analyze(
        root,
        complete
    )

    if not ok then
        if complete then
            complete(nil, err)
        else
            notify(err, vim.log.levels.WARN)
        end
    end

    return ok, err
end

function M.get_result(root)
    root = M.find_root(root)

    if not root then
        return nil
    end

    return results[root]
end

function M.clear_cache(root)
    root = M.find_root(root)

    if not root then
        return nil, "Go project not found"
    end

    return runner.clear_cache(root)
end

function M.is_running()
    return runner.is_running()
end

function M.cancel()
    if not runner.cancel() then
        notify(
            "No active analysis",
            vim.log.levels.INFO
        )
    end
end

function M.open(path)
    local ok, setup_error = M.setup()

    if not ok then
        notify(
            setup_error,
            vim.log.levels.ERROR
        )

        return
    end

    local root, err = M.find_root(path)

    if not root then
        notify(
            err or "Go project not found",
            vim.log.levels.ERROR
        )

        return
    end

    if runner.is_running() then
        notify(
            "Analysis is already running",
            vim.log.levels.WARN
        )

        return
    end

    local started, start_error = M.analyze(
        root,
        function(result)
            if not result then
                return
            end

            view.open(
                result,
                {
                    refresh = M.refresh,
                },
                config.get(
                    "appearance",
                    "default_tab"
                )
            )
        end
    )

    if not started then
        notify(
            start_error,
            vim.log.levels.ERROR
        )
    end
end

return M
