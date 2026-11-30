local M = {}
function M.select(spec)
    local options = spec.options or {}
    return vim.ui.select(spec.items, options, spec.on_select)
end
function M.input(spec)
    return vim.ui.input(spec.options or {}, spec.on_submit)
end
function M.picker(spec)
    if spec.backend == "fzf" then
        local options = vim.tbl_extend("force", {}, spec)
        options.backend, options.source = nil, nil
        return require("fzf-lua")[assert(spec.source)](options)
    end
    return require("snacks").picker.pick(spec)
end
function M.terminal(spec)
    local options = vim.tbl_extend("force", {}, spec)
    options.command = nil
    return require("snacks").terminal.open(spec.command, options)
end
return M
