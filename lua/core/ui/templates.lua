local M = {}

function M.expand(options)
    local template = options.template
    if not template then return options end
    options = vim.tbl_extend("force", {}, options)
    if template == "raw" then
        options.components = { { type = "lines", items = options.lines or {}, color = options.color } }
    elseif template == "table" then
        local body = vim.tbl_extend("force", {}, options.table or {}, {
            type = "table", id = (options.table or {}).id or "rows",
            columns = options.columns or (options.table or {}).columns,
            rows = options.rows or (options.table or {}).rows,
        })
        options.components = {
            { type = "heading", text = options.heading or options.title },
            { type = "group", items = options.header or {} },
            body,
            { type = "group", items = options.extra or {} },
        }
    else
        error("Unknown UI template: " .. tostring(template))
    end
    return options
end

return M
