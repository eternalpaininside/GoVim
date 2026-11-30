local M = {}
function M.run(spec)
    local function error_message(message)
        vim.notify(message, spec.level or vim.log.levels.ERROR, { title = spec.title })
    end
    if spec.executable and vim.fn.executable(spec.executable) ~= 1 then
        error_message(spec.missing or spec.executable .. " not found")
        return
    end
    return vim.system(spec.command, { cwd = spec.cwd, text = true }, function(result)
        vim.schedule(function()
            if result.code ~= 0 then error_message((spec.error or "Command failed") .. (spec.include_stderr == false and "" or "\n" .. (result.stderr or ""))); return end
            if spec.parent and not vim.api.nvim_win_is_valid(spec.parent) then return end
            spec.complete(result.stdout or "")
        end)
    end)
end
return M
