local M = {}

function M.confirm(prompt, label, callback)
    vim.ui.select({ "Cancel", label }, { prompt = prompt }, function(choice)
        if choice == label then callback() end
    end)
end

local function apply(options, ...)
    local ok, err = options.apply(...)
    if not ok and options.error then options.error(err) end
    if (ok or options.complete_on_error) and options.complete then options.complete(ok) end
end

-- Storage functions stay with their domain; these helpers share only prompting,
-- cancellation, error reporting and the success/refresh policy.
function M.rename(options)
    vim.ui.input({ prompt = options.prompt or "Snapshot name: ", default = options.default }, function(name)
        if name == nil or (options.accept and not options.accept(name)) then return end
        apply(options, name)
    end)
end

function M.remove(options)
    M.confirm(options.prompt, options.label or "Delete", function() apply(options) end)
end

return M
