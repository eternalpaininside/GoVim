local M = {}
function M.open(spec)
    local state = spec.state or {}
    local function error_message(err) if spec.error then spec.error(err) end end
    local commands = vim.tbl_extend("force", {}, spec.commands or {})
    if spec.sort_modes then commands.s = { field = "sort", choices = spec.sort_modes, reset = spec.main_table or "entries" } end
    if spec.filter_modes then commands.f = { field = "filter", choices = spec.filter_modes, reset = spec.main_table or "entries" } end
    if spec.open then commands["<CR>"] = { selected = true, close = spec.close_on_open ~= false, run = function(row) spec.open(row) end }; commands.o = commands["<CR>"] end
    if spec.activate then commands.a = { selected = true, reload = true, run = function(row) return spec.activate(row) end } end
    if spec.rename then commands[spec.rename_key or "n"] = {
        selected = true, input = true, default = function(row) return row.name or "" end, reload = true,
        run = function(row, _, _, name)
            local ok, err = spec.rename(row, name)
            if not ok then error_message(err); return false end
        end,
    } end
    if spec.remove then commands[spec.remove_key or "d"] = {
        selected = true, confirm = function(row) return "Delete " .. (spec.name and spec.name(row) or row.name or "snapshot") .. "?" end, reload = true,
        run = function(row)
            local ok, err = spec.remove(row)
            if not ok then if spec.remove_error ~= false then error_message(err) end; return false end
        end,
    } end
    if spec.clear then commands[spec.clear_key or "D"] = {
        confirm = spec.clear_prompt or "Delete all coverage snapshots?", label = "Delete all", reload = true,
        run = function() spec.clear() end,
    } end
    local options = require("core.ui.templates").expand(vim.tbl_extend("force", {}, spec, {
        template = "table", rows = spec.rows or (spec.table or {}).rows or function(current) return current.entries or {} end,
    }))
    options.header = nil -- already expanded into the table template
    options.state, options.commands = state, commands
    options.main_table = spec.main_table or (spec.table or {}).id or "entries"
    options.navigation, options.select_first = true, true
    return require("core.ui.report").open(options)
end
return M
